// PoC 環境の設定値。職場向けにはこのファイル（または別ファイル）を差し替える想定（docs/01, docs/08）。
export interface PmConfig {
  /** スタック名・リソース名の接頭辞 */
  prefix: string;
  region: string;
  /** EC2 インスタンスタイプ（先頭が優先。スポット時は複数指定で確保しやすくなる） */
  instanceTypes: string[];
  /** true: スポット優先 / false: オンデマンド */
  useSpot: boolean;
  /** データ EBS（PostgreSQL・添付ファイル・バックアップ一時領域）のサイズ */
  dataVolumeGiB: number;
  rootVolumeGiB: number;
  /** CloudWatch Logs の保持日数 */
  logRetentionDays: 1 | 3 | 5 | 7 | 14 | 30;
  /** 消し忘れ防止の自動停止（EventBridge Scheduler の cron 式, タイムゾーンは scheduleTimezone） */
  autoStopCron: string;
  /** 平日日中だけ動かす場合の起動 cron（職場向けの検証用。undefined なら自動起動しない） */
  autoStartCron?: string;
  scheduleTimezone: string;
  /** 月額予算アラート（USD）。alertEmail がある場合のみ作成 */
  monthlyBudgetUsd: number;
  alertEmail?: string;
  /** S3 バックアップの保持日数 */
  backupRetentionDays: number;
  /** SSM Parameter Store のパス（SecureString は scripts/init-secrets.sh で作成） */
  ssmPrefix: string;
}

export const config: PmConfig = {
  prefix: 'RedminePm',
  region: process.env.PM_REGION ?? 'ap-northeast-1',
  instanceTypes: ['t4g.small'],
  useSpot: true,
  dataVolumeGiB: 10,
  rootVolumeGiB: 30,
  logRetentionDays: 7,
  autoStopCron: 'cron(0 2 * * ? *)', // 毎日 2:00 に停止
  // 職場向けの「平日日中のみ稼働」を試す場合:
  // autoStartCron: 'cron(50 7 ? * MON-FRI *)',
  scheduleTimezone: 'Asia/Tokyo',
  monthlyBudgetUsd: 10,
  alertEmail: process.env.PM_ALERT_EMAIL,
  backupRetentionDays: 30,
  ssmPrefix: '/redmine-pm',
};
