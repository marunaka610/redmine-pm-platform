import * as path from 'node:path';
import { fileURLToPath } from 'node:url';
import { CfnOutput, Duration, IgnoreMode, RemovalPolicy, Stack, type StackProps } from 'aws-cdk-lib';
import * as autoscaling from 'aws-cdk-lib/aws-autoscaling';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as ecrAssets from 'aws-cdk-lib/aws-ecr-assets';
import * as ecs from 'aws-cdk-lib/aws-ecs';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as logs from 'aws-cdk-lib/aws-logs';
import type * as s3 from 'aws-cdk-lib/aws-s3';
import * as ssm from 'aws-cdk-lib/aws-ssm';
import type { Construct } from 'constructs';
import type { PmConfig } from '../config.js';

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');

export interface ComputeStackProps extends StackProps {
  config: PmConfig;
  vpc: ec2.IVpc;
  subnet: ec2.ISubnet;
  instanceSg: ec2.ISecurityGroup;
  dataVolume: ec2.IVolume;
  backupBucket: s3.IBucket;
}

/** データ EBS をマウントし終えたインスタンスにだけタスクを置くための属性 */
const DATA_ATTR = 'redmine-pm.data';

/**
 * ECS on EC2（単一インスタンス・使う時だけ起動）。
 * ASG の desired は scripts/up.sh・down.sh で 0/1 を切り替える（CDK では min=0, max=1 のみ設定）。
 */
export class ComputeStack extends Stack {
  readonly cluster: ecs.Cluster;
  readonly asg: autoscaling.AutoScalingGroup;
  readonly service: ecs.Ec2Service;

  constructor(scope: Construct, id: string, props: ComputeStackProps) {
    super(scope, id, props);
    const { config } = props;

    this.cluster = new ecs.Cluster(this, 'Cluster', {
      vpc: props.vpc,
      containerInsightsV2: ecs.ContainerInsights.DISABLED,
    });

    // ---------------------------------------------------------------- インスタンス
    const role = new iam.Role(this, 'InstanceRole', {
      assumedBy: new iam.ServicePrincipal('ec2.amazonaws.com'),
      managedPolicies: [
        // Session Manager（ポートフォワード）と Run Command（シード・バックアップ）
        iam.ManagedPolicy.fromAwsManagedPolicyName('AmazonSSMManagedInstanceCore'),
      ],
    });
    role.addToPolicy(new iam.PolicyStatement({
      actions: ['ec2:AttachVolume'],
      resources: [
        Stack.of(this).formatArn({ service: 'ec2', resource: 'volume', resourceName: props.dataVolume.volumeId }),
        Stack.of(this).formatArn({ service: 'ec2', resource: 'instance', resourceName: '*' }),
      ],
    }));
    role.addToPolicy(new iam.PolicyStatement({ actions: ['ec2:DescribeVolumes'], resources: ['*'] }));
    props.backupBucket.grantReadWrite(role);
    // scripts/seed.sh がホスト上で admin 初期パスワードを読む（Run Command に値を載せないため）
    role.addToPolicy(new iam.PolicyStatement({
      actions: ['ssm:GetParameter'],
      resources: [this.formatArn({ service: 'ssm', resource: 'parameter', resourceName: `${config.ssmPrefix.replace(/^\//, '')}/admin-password` })],
    }));

    const userData = ec2.UserData.forLinux();
    userData.addCommands(...bootScript(props.dataVolume.volumeId, Stack.of(this).region));

    const launchTemplate = new ec2.LaunchTemplate(this, 'LaunchTemplate', {
      machineImage: ecs.EcsOptimizedImage.amazonLinux2023(ecs.AmiHardwareType.ARM),
      instanceType: new ec2.InstanceType(config.instanceTypes[0]),
      role,
      securityGroup: props.instanceSg,
      userData,
      requireImdsv2: true,
      httpPutResponseHopLimit: 2,
      associatePublicIpAddress: true, // アウトバウンド用（インバウンドは SG で全閉）
      blockDevices: [{
        deviceName: '/dev/xvda',
        volume: ec2.BlockDeviceVolume.ebs(config.rootVolumeGiB, {
          volumeType: ec2.EbsDeviceVolumeType.GP3, encrypted: true, deleteOnTermination: true,
        }),
      }],
    });

    this.asg = new autoscaling.AutoScalingGroup(this, 'Asg', {
      vpc: props.vpc,
      vpcSubnets: { subnets: [props.subnet] }, // データ EBS と同じ AZ に固定
      minCapacity: 0,
      maxCapacity: 1,
      mixedInstancesPolicy: {
        launchTemplate,
        launchTemplateOverrides: config.instanceTypes.map((t) => ({ instanceType: new ec2.InstanceType(t) })),
        instancesDistribution: {
          onDemandBaseCapacity: 0,
          onDemandPercentageAboveBaseCapacity: config.useSpot ? 0 : 100,
          spotAllocationStrategy: autoscaling.SpotAllocationStrategy.PRICE_CAPACITY_OPTIMIZED,
        },
      },
      newInstancesProtectedFromScaleIn: false,
    });

    const capacityProvider = new ecs.AsgCapacityProvider(this, 'CapacityProvider', {
      autoScalingGroup: this.asg,
      enableManagedScaling: false,
      enableManagedTerminationProtection: false,
      enableManagedDraining: true,
      spotInstanceDraining: config.useSpot,
      machineImageType: ecs.MachineImageType.AMAZON_LINUX_2,
    });
    this.cluster.addAsgCapacityProvider(capacityProvider);

    // ---------------------------------------------------------------- タスク
    const logGroup = new logs.LogGroup(this, 'Logs', {
      retention: config.logRetentionDays,
      removalPolicy: RemovalPolicy.DESTROY,
    });
    const params = new Map<string, ssm.IParameter>();
    const secret = (name: string) => {
      if (!params.has(name)) {
        params.set(name, ssm.StringParameter.fromSecureStringParameterAttributes(this, `Param-${name}`, {
          parameterName: `${config.ssmPrefix}/${name}`,
        }));
      }
      return ecs.Secret.fromSsmParameter(params.get(name)!);
    };

    const taskDef = new ecs.Ec2TaskDefinition(this, 'TaskDef', {
      networkMode: ecs.NetworkMode.HOST,
      volumes: [
        { name: 'pgdata', host: { sourcePath: '/data/postgres' } },
        { name: 'files', host: { sourcePath: '/data/redmine-files' } },
      ],
    });

    const postgres = taskDef.addContainer('postgres', {
      image: ecs.ContainerImage.fromRegistry('public.ecr.aws/docker/library/postgres:17-alpine'),
      memoryReservationMiB: 256,
      environment: {
        POSTGRES_USER: 'redmine',
        POSTGRES_DB: 'redmine',
        PGDATA: '/var/lib/postgresql/data/pgdata',
      },
      secrets: { POSTGRES_PASSWORD: secret('db-password') },
      // host ネットワークのため localhost のみで待ち受ける
      command: ['postgres', '-c', 'listen_addresses=127.0.0.1', '-c', 'shared_buffers=128MB', '-c', 'max_connections=30'],
      healthCheck: {
        command: ['CMD-SHELL', 'pg_isready -h 127.0.0.1 -U redmine'],
        interval: Duration.seconds(10), retries: 6, startPeriod: Duration.seconds(30),
      },
      stopTimeout: Duration.seconds(60),
      logging: ecs.LogDrivers.awsLogs({ logGroup, streamPrefix: 'postgres' }),
    });
    postgres.addMountPoints({ containerPath: '/var/lib/postgresql/data', sourceVolume: 'pgdata', readOnly: false });

    const redmineImage = new ecrAssets.DockerImageAsset(this, 'RedmineImage', {
      directory: repoRoot,
      file: 'docker/redmine/Dockerfile',
      platform: ecrAssets.Platform.LINUX_ARM64,
      ignoreMode: IgnoreMode.DOCKER,
    });
    const redmine = taskDef.addContainer('redmine', {
      image: ecs.ContainerImage.fromDockerImageAsset(redmineImage),
      memoryReservationMiB: 768,
      environment: {
        REDMINE_DB_POSTGRES: '127.0.0.1',
        REDMINE_DB_USERNAME: 'redmine',
        REDMINE_DB_DATABASE: 'redmine',
      },
      secrets: {
        REDMINE_DB_PASSWORD: secret('db-password'),
        SECRET_KEY_BASE: secret('secret-key-base'),
      },
      healthCheck: {
        command: ['CMD-SHELL', 'wget -q -O /dev/null http://127.0.0.1:3000/login || exit 1'],
        interval: Duration.seconds(30), retries: 5, startPeriod: Duration.seconds(300),
      },
      logging: ecs.LogDrivers.awsLogs({ logGroup, streamPrefix: 'redmine' }),
    });
    redmine.addMountPoints({ containerPath: '/usr/src/redmine/files', sourceVolume: 'files', readOnly: false });
    redmine.addContainerDependencies({ container: postgres, condition: ecs.ContainerDependencyCondition.HEALTHY });

    const caddyImage = new ecrAssets.DockerImageAsset(this, 'CaddyImage', {
      directory: path.join(repoRoot, 'docker/caddy'),
      platform: ecrAssets.Platform.LINUX_ARM64,
    });
    const caddy = taskDef.addContainer('caddy', {
      image: ecs.ContainerImage.fromDockerImageAsset(caddyImage),
      memoryReservationMiB: 32,
      logging: ecs.LogDrivers.awsLogs({ logGroup, streamPrefix: 'caddy' }),
    });
    caddy.addContainerDependencies({ container: redmine, condition: ecs.ContainerDependencyCondition.START });

    this.service = new ecs.Ec2Service(this, 'Service', {
      cluster: this.cluster,
      taskDefinition: taskDef,
      desiredCount: 1,
      minHealthyPercent: 0, // 1 台構成: 入れ替え時は停止してから起動（ポート競合回避）
      maxHealthyPercent: 100,
      capacityProviderStrategies: [{ capacityProvider: capacityProvider.capacityProviderName, weight: 1 }],
      placementConstraints: [ecs.PlacementConstraint.memberOf(`attribute:${DATA_ATTR} == mounted`)],
      circuitBreaker: { enable: false },
    });

    new CfnOutput(this, 'ClusterName', { value: this.cluster.clusterName });
    new CfnOutput(this, 'ServiceName', { value: this.service.serviceName });
    new CfnOutput(this, 'AsgName', { value: this.asg.autoScalingGroupName });
    new CfnOutput(this, 'BackupBucketName', { value: props.backupBucket.bucketName });
    new CfnOutput(this, 'LogGroupName', { value: logGroup.logGroupName });
  }
}

/**
 * 起動時処理（ADR-0002）: データ EBS のアタッチ・マウント、スワップ作成、ECS エージェント設定。
 * ECS エージェントはユーザーデータ完了後に起動するため、マウント前にタスクが置かれることはない。
 * 念のため、マウント完了時にだけインスタンス属性を付け、サービス側の配置制約で確認する。
 */
function bootScript(volumeId: string, region: string): string[] {
  return [
    'set -euxo pipefail',
    `VOLUME_ID=${volumeId}`,
    `export AWS_DEFAULT_REGION=${region}`,
    'command -v aws >/dev/null || dnf install -y awscli-2',
    'TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")',
    'INSTANCE_ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)',
    // 前のインスタンスからのデタッチ完了を待ってからアタッチ
    'for i in $(seq 1 60); do',
    '  STATE=$(aws ec2 describe-volumes --volume-ids "$VOLUME_ID" --query "Volumes[0].State" --output text)',
    '  [ "$STATE" = "available" ] && break; sleep 5',
    'done',
    'aws ec2 attach-volume --volume-id "$VOLUME_ID" --instance-id "$INSTANCE_ID" --device /dev/xvdf',
    'DEV=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${VOLUME_ID/-/}',
    'for i in $(seq 1 60); do [ -e "$DEV" ] && break; sleep 2; done',
    '[ -e "$DEV" ]',
    'blkid "$DEV" || mkfs.xfs -L redmine-data "$DEV"',
    'mkdir -p /data && mount "$DEV" /data',
    'mkdir -p /data/postgres /data/redmine-files /data/backup',
    'chown 70:70 /data/postgres && chmod 700 /data/postgres',  // postgres (alpine) の uid
    'chown 999:999 /data/redmine-files',                       // redmine 公式イメージの uid
    // スワップ（メモリ逼迫時の OOM 回避）
    'if [ ! -f /swapfile ]; then fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile; fi',
    'swapon /swapfile || true',
    `echo 'ECS_INSTANCE_ATTRIBUTES={"${DATA_ATTR}":"mounted"}' >> /etc/ecs/ecs.config`,
    "echo 'ECS_ENABLE_TASK_IAM_ROLE_NETWORK_HOST=true' >> /etc/ecs/ecs.config",
  ];
}
