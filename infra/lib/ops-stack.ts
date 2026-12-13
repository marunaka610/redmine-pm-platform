import { Stack, type StackProps } from 'aws-cdk-lib';
import type * as autoscaling from 'aws-cdk-lib/aws-autoscaling';
import * as budgets from 'aws-cdk-lib/aws-budgets';
import type * as ecs from 'aws-cdk-lib/aws-ecs';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as scheduler from 'aws-cdk-lib/aws-scheduler';
import type { Construct } from 'constructs';
import type { PmConfig } from '../config.js';

export interface OpsStackProps extends StackProps {
  config: PmConfig;
  asg: autoscaling.AutoScalingGroup;
  cluster: ecs.ICluster;
  service: ecs.Ec2Service;
}

/**
 * 消し忘れ防止の自動停止（任意で平日朝の自動起動）と月額予算アラート。
 * 停止は「ECS サービスを 0 → 5 分後に ASG を 0」の順にして、PostgreSQL を正常終了させる。
 */
export class OpsStack extends Stack {
  constructor(scope: Construct, id: string, props: OpsStackProps) {
    super(scope, id, props);
    const { config } = props;

    const role = new iam.Role(this, 'SchedulerRole', {
      assumedBy: new iam.ServicePrincipal('scheduler.amazonaws.com'),
    });
    role.addToPolicy(new iam.PolicyStatement({
      actions: ['autoscaling:UpdateAutoScalingGroup'],
      resources: [props.asg.autoScalingGroupArn],
    }));
    role.addToPolicy(new iam.PolicyStatement({
      actions: ['ecs:UpdateService'],
      resources: [props.service.serviceArn],
    }));

    const schedule = (id: string, cron: string, target: string, input: object) =>
      new scheduler.CfnSchedule(this, id, {
        scheduleExpression: cron,
        scheduleExpressionTimezone: config.scheduleTimezone,
        flexibleTimeWindow: { mode: 'OFF' },
        target: { arn: target, roleArn: role.roleArn, input: JSON.stringify(input) },
      });

    const ecsUpdate = 'arn:aws:scheduler:::aws-sdk:ecs:updateService';
    const asgUpdate = 'arn:aws:scheduler:::aws-sdk:autoscaling:updateAutoScalingGroup';
    const svc = { Cluster: props.cluster.clusterName, Service: props.service.serviceName };
    const asg = { AutoScalingGroupName: props.asg.autoScalingGroupName };

    schedule('AutoStopService', minusMinutes(config.autoStopCron, 5), ecsUpdate, { ...svc, DesiredCount: 0 });
    schedule('AutoStopAsg', config.autoStopCron, asgUpdate, { ...asg, DesiredCapacity: 0 });
    if (config.autoStartCron) {
      schedule('AutoStartAsg', config.autoStartCron, asgUpdate, { ...asg, DesiredCapacity: 1 });
      schedule('AutoStartService', config.autoStartCron, ecsUpdate, { ...svc, DesiredCount: 1 });
    }

    if (config.alertEmail) {
      new budgets.CfnBudget(this, 'Budget', {
        budget: {
          budgetType: 'COST',
          timeUnit: 'MONTHLY',
          budgetLimit: { amount: config.monthlyBudgetUsd, unit: 'USD' },
        },
        notificationsWithSubscribers: [50, 100].map((threshold) => ({
          notification: { notificationType: 'ACTUAL', comparisonOperator: 'GREATER_THAN', threshold },
          subscribers: [{ subscriptionType: 'EMAIL', address: config.alertEmail! }],
        })),
      });
    }
  }
}

/** cron(m h ...) の分を n 分前にずらす（単純な形式のみ対応） */
export function minusMinutes(cron: string, n: number): string {
  const m = /^cron\((\d+) (\d+) (.+)\)$/.exec(cron);
  if (!m) throw new Error(`unsupported cron: ${cron}`);
  let minute = Number(m[1]) - n;
  let hour = Number(m[2]);
  if (minute < 0) { minute += 60; hour = (hour + 23) % 24; }
  return `cron(${minute} ${hour} ${m[3]})`;
}
