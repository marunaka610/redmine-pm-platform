import assert from 'node:assert/strict';
import { test } from 'node:test';
import { App } from 'aws-cdk-lib';
import { Match, Template } from 'aws-cdk-lib/assertions';
import { config } from '../config.js';
import { ComputeStack } from '../lib/compute-stack.js';
import { DataStack } from '../lib/data-stack.js';
import { NetworkStack } from '../lib/network-stack.js';
import { minusMinutes, OpsStack } from '../lib/ops-stack.js';

const app = new App();
const network = new NetworkStack(app, 'N');
const data = new DataStack(app, 'D', { config, subnet: network.subnet });
const compute = new ComputeStack(app, 'C', {
  config, vpc: network.vpc, subnet: network.subnet, instanceSg: network.instanceSg,
  dataVolume: data.dataVolume, backupBucket: data.backupBucket,
});
const ops = new OpsStack(app, 'O', { config, asg: compute.asg, cluster: compute.cluster, service: compute.service });
const n = Template.fromStack(network);
const d = Template.fromStack(data);
const c = Template.fromStack(compute);
const o = Template.fromStack(ops);

test('インバウンドを一切開けない（ADR-0005）', () => {
  const sgs = n.findResources('AWS::EC2::SecurityGroup');
  for (const sg of Object.values(sgs)) {
    assert.equal(sg.Properties.SecurityGroupIngress, undefined);
  }
  n.resourceCountIs('AWS::EC2::SecurityGroupIngress', 0);
  n.resourceCountIs('AWS::EC2::NatGateway', 0);
});

test('データ EBS と S3 は削除しない（RETAIN）', () => {
  d.hasResource('AWS::EC2::Volume', { DeletionPolicy: 'Retain', Properties: { Encrypted: true, VolumeType: 'gp3' } });
  d.hasResource('AWS::S3::Bucket', { DeletionPolicy: 'Retain' });
  d.resourceCountIs('AWS::DLM::LifecyclePolicy', 1);
});

test('ASG は min 0 / max 1 で desired を持たない（up/down スクリプトで制御）', () => {
  c.hasResourceProperties('AWS::AutoScaling::AutoScalingGroup', {
    MinSize: '0', MaxSize: '1', DesiredCapacity: Match.absent(),
  });
});

test('IMDSv2 必須', () => {
  c.hasResourceProperties('AWS::EC2::LaunchTemplate', {
    LaunchTemplateData: Match.objectLike({ MetadataOptions: Match.objectLike({ HttpTokens: 'required' }) }),
  });
});

test('PostgreSQL は localhost のみで待ち受け、タスクはデータ EBS マウント済みのインスタンスにだけ置く', () => {
  c.hasResourceProperties('AWS::ECS::TaskDefinition', {
    NetworkMode: 'host',
    ContainerDefinitions: Match.arrayWith([
      Match.objectLike({ Name: 'postgres', Command: Match.arrayWith(['listen_addresses=127.0.0.1']) }),
    ]),
  });
  c.hasResourceProperties('AWS::ECS::Service', {
    PlacementConstraints: [{ Type: 'memberOf', Expression: 'attribute:redmine-pm.data == mounted' }],
    DeploymentConfiguration: Match.objectLike({ MinimumHealthyPercent: 0, MaximumPercent: 100 }),
  });
});

test('秘密情報は SSM Parameter Store から注入する', () => {
  const td = Object.values(c.findResources('AWS::ECS::TaskDefinition'))[0];
  const redmine = td.Properties.ContainerDefinitions.find((x: { Name: string }) => x.Name === 'redmine');
  const names = redmine.Secrets.map((s: { Name: string }) => s.Name).sort();
  assert.deepEqual(names, ['REDMINE_DB_PASSWORD', 'SECRET_KEY_BASE']);
  assert.equal(JSON.stringify(redmine.Environment).includes('PASSWORD'), false);
});

test('消し忘れ防止: サービス停止 → 5 分後に ASG を 0 台', () => {
  o.hasResourceProperties('AWS::Scheduler::Schedule', { ScheduleExpression: 'cron(55 1 * * ? *)' });
  o.hasResourceProperties('AWS::Scheduler::Schedule', { ScheduleExpression: 'cron(0 2 * * ? *)' });
});

test('minusMinutes', () => {
  assert.equal(minusMinutes('cron(0 2 * * ? *)', 5), 'cron(55 1 * * ? *)');
  assert.equal(minusMinutes('cron(10 20 * * ? *)', 5), 'cron(5 20 * * ? *)');
  assert.equal(minusMinutes('cron(0 0 * * ? *)', 5), 'cron(55 23 * * ? *)');
});
