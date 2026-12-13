import { Duration, RemovalPolicy, Size, Stack, Tags, type StackProps } from 'aws-cdk-lib';
import * as dlm from 'aws-cdk-lib/aws-dlm';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as s3 from 'aws-cdk-lib/aws-s3';
import type { Construct } from 'constructs';
import type { PmConfig } from '../config.js';

export interface DataStackProps extends StackProps {
  config: PmConfig;
  subnet: ec2.ISubnet;
}

/**
 * 消してはいけないデータ: 永続データ EBS・バックアップ用 S3（RETAIN）と、EBS の週次スナップショット（ADR-0002）。
 */
export class DataStack extends Stack {
  readonly dataVolume: ec2.Volume;
  readonly backupBucket: s3.Bucket;

  constructor(scope: Construct, id: string, props: DataStackProps) {
    super(scope, id, props);
    const { config } = props;

    // インスタンスを作り直しても残るデータ用ボリューム。EC2 と同じ AZ に置く
    this.dataVolume = new ec2.Volume(this, 'DataVolume', {
      availabilityZone: props.subnet.availabilityZone,
      size: Size.gibibytes(config.dataVolumeGiB),
      volumeType: ec2.EbsDeviceVolumeType.GP3,
      encrypted: true,
      removalPolicy: RemovalPolicy.RETAIN,
    });
    Tags.of(this.dataVolume).add('redmine-pm:role', 'data');

    this.backupBucket = new s3.Bucket(this, 'BackupBucket', {
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.S3_MANAGED,
      enforceSSL: true,
      versioned: false,
      removalPolicy: RemovalPolicy.RETAIN,
      lifecycleRules: [{ expiration: Duration.days(config.backupRetentionDays) }],
    });

    // データ EBS の週次スナップショット（4 世代）
    const dlmRole = new iam.Role(this, 'DlmRole', {
      assumedBy: new iam.ServicePrincipal('dlm.amazonaws.com'),
      managedPolicies: [
        iam.ManagedPolicy.fromAwsManagedPolicyName('service-role/AWSDataLifecycleManagerServiceRole'),
      ],
    });
    new dlm.CfnLifecyclePolicy(this, 'SnapshotPolicy', {
      description: 'redmine-pm data volume weekly snapshot',
      state: 'ENABLED',
      executionRoleArn: dlmRole.roleArn,
      policyDetails: {
        resourceTypes: ['VOLUME'],
        targetTags: [{ key: 'redmine-pm:role', value: 'data' }],
        schedules: [
          {
            name: 'weekly',
            createRule: { cronExpression: 'cron(0 18 ? * SUN *)' }, // UTC（日本時間 月曜 3:00）
            retainRule: { count: 4 },
            copyTags: true,
          },
        ],
      },
    });
  }
}
