import { App, Tags } from 'aws-cdk-lib';
import { config } from '../config.js';
import { ComputeStack } from '../lib/compute-stack.js';
import { DataStack } from '../lib/data-stack.js';
import { NetworkStack } from '../lib/network-stack.js';
import { OpsStack } from '../lib/ops-stack.js';

const app = new App();
const env = { account: process.env.CDK_DEFAULT_ACCOUNT, region: config.region };
const p = config.prefix;

const network = new NetworkStack(app, `${p}Network`, { env });
const data = new DataStack(app, `${p}Data`, { env, config, subnet: network.subnet });
const compute = new ComputeStack(app, `${p}Compute`, {
  env,
  config,
  vpc: network.vpc,
  subnet: network.subnet,
  instanceSg: network.instanceSg,
  dataVolume: data.dataVolume,
  backupBucket: data.backupBucket,
});
new OpsStack(app, `${p}Ops`, {
  env, config, asg: compute.asg, cluster: compute.cluster, service: compute.service,
});

Tags.of(app).add('project', 'redmine-pm-poc');
