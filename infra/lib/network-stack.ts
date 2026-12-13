import { Stack, type StackProps } from 'aws-cdk-lib';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import type { Construct } from 'constructs';

/**
 * 1 AZ・Public Subnet のみ・NAT なしの VPC と、インバウンド全閉のセキュリティグループ（ADR-0001, ADR-0005）。
 * アクセスは SSM Session Manager のポートフォワードのみ。
 */
export class NetworkStack extends Stack {
  readonly vpc: ec2.Vpc;
  readonly subnet: ec2.ISubnet;
  readonly instanceSg: ec2.SecurityGroup;

  constructor(scope: Construct, id: string, props?: StackProps) {
    super(scope, id, props);

    this.vpc = new ec2.Vpc(this, 'Vpc', {
      maxAzs: 1,
      natGateways: 0,
      ipAddresses: ec2.IpAddresses.cidr('10.40.0.0/24'),
      subnetConfiguration: [{ name: 'public', subnetType: ec2.SubnetType.PUBLIC, cidrMask: 26 }],
      restrictDefaultSecurityGroup: true,
    });
    this.subnet = this.vpc.publicSubnets[0];

    this.instanceSg = new ec2.SecurityGroup(this, 'InstanceSg', {
      vpc: this.vpc,
      description: 'Redmine PM instance: no inbound, HTTPS outbound only',
      allowAllOutbound: false,
    });
    // ECR / S3 / SSM / CloudWatch Logs / ECS への接続用。インバウンドは一切開けない
    this.instanceSg.addEgressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(443), 'HTTPS to AWS APIs');
  }
}
