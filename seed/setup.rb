# frozen_string_literal: true

# PM 用の Redmine 標準設定（docs/05-redmine-config.md）を投入する。
# トラッカー・ステータス・カスタムフィールド・ロールは REST API で作成できないため rails runner で実行する。
# 何度実行しても同じ状態になる（冪等）。
#
#   bin/rails runner -e production pm_seed/setup.rb
#
# 環境変数:
#   REDMINE_ADMIN_PASSWORD  指定すると admin のパスワードを設定する（未指定なら変更しない）

module PmSeed
  module_function

  def log(msg) = puts("[seed] #{msg}")

  # ---------------------------------------------------------------- 設定
  def settings!
    {
      'rest_api_enabled' => '1',
      'login_required' => '1',
      'default_language' => 'ja',
      'force_default_language_for_anonymous' => '1',
      'text_formatting' => 'common_mark',
      'issue_done_ratio' => 'issue_field',
      'parent_issue_dates' => 'derived',
      'parent_issue_priority' => 'derived',
      'parent_issue_done_ratio' => 'derived',
      'display_subprojects_issues' => '1',
      'default_projects_public' => '0',
      'default_projects_modules' => %w[issue_tracking time_tracking wiki files gantt calendar],
      'date_format' => '%Y-%m-%d',
      'user_format' => 'lastname_firstname'
    }.each { |k, v| Setting.send("#{k}=", v) }
    log 'settings'
  end

  # ------------------------------------------------------- 既定データ（優先度・作業分類など）
  def default_data!
    if Redmine::DefaultData::Loader.no_data?
      Redmine::DefaultData::Loader.load('ja')
      log 'loaded Redmine default data (ja)'
    end
    %w[要件定義 設計 製造 テスト レビュー 管理].each_with_index do |name, i|
      TimeEntryActivity.find_or_create_by!(name: name, project_id: nil) { |a| a.position = 10 + i; a.active = true }
    end
  end

  # ---------------------------------------------------------------- ステータス
  STATUSES = [
    # name, closed
    ['新規', false], ['対応中', false], ['レビュー待ち', false],
    ['調査中', false], ['修正中', false], ['修正完了', false],
    ['識別', false], ['対応計画済', false], ['監視中', false],
    ['完了', true], ['却下', true], ['確認済', true], ['対応不要', true], ['クローズ', true], ['顕在化', true],
    ['承認', true], ['差戻し', false]
  ].freeze

  def statuses!
    STATUSES.each_with_index do |(name, closed), i|
      s = IssueStatus.find_or_initialize_by(name: name)
      s.is_closed = closed
      s.position = i + 1
      s.save!
    end
    log "statuses: #{IssueStatus.count}"
  end

  def status(name) = IssueStatus.find_by!(name: name)

  # ---------------------------------------------------------------- トラッカー
  # name => [既定ステータス, 利用ステータス]
  COMMON = %w[新規 対応中 レビュー待ち 完了 却下].freeze
  TRACKERS = {
    'タスク' => ['新規', COMMON],
    'マイルストーン' => ['新規', %w[新規 完了]],
    '不具合' => ['新規', %w[新規 調査中 修正中 修正完了 確認済 対応不要]],
    'レビュー指摘' => ['新規', %w[新規 対応中 修正完了 確認済 対応不要]],
    '課題' => ['新規', COMMON],
    'リスク' => ['識別', %w[識別 対応計画済 監視中 クローズ 顕在化]],
    '変更要求' => ['新規', %w[新規 対応中 レビュー待ち 承認 却下]],
    'QA' => ['新規', %w[新規 対応中 完了]],
    'テスト実績' => ['完了', %w[完了]],
    '文書承認' => ['新規', %w[新規 レビュー待ち 差戻し 承認]]
  }.freeze

  def trackers!
    TRACKERS.each_with_index do |(name, (default, _)), i|
      t = Tracker.find_or_initialize_by(name: name)
      t.default_status = status(default)
      t.position = i + 1
      t.core_fields = Tracker::CORE_FIELDS if t.new_record?
      t.save!
    end
    # 既定データのトラッカー（バグ・機能・サポート）はチケットが無ければ削除
    (Tracker.where.not(name: TRACKERS.keys)).each do |t|
      t.destroy if Issue.where(tracker_id: t.id).none?
    end
    log "trackers: #{Tracker.order(:position).pluck(:name).join(', ')}"
  end

  # ---------------------------------------------------------------- ロール
  def roles!
    all = Redmine::AccessControl.permissions.reject(&:public?).map(&:name)
    member = %i[
      view_issues add_issues edit_issues edit_own_issues add_issue_notes edit_own_issue_notes
      view_private_notes_of_issues manage_subtasks manage_issue_relations add_issue_watchers view_issue_watchers
      save_queries view_gantt view_calendar view_time_entries log_time edit_own_time_entries
      view_wiki_pages view_wiki_edits edit_wiki_pages export_wiki_pages view_files manage_files
      view_documents
    ]
    customer = %i[view_issues add_issues add_issue_notes view_gantt view_calendar view_wiki_pages view_files]
    # AI エージェント: 閲覧＋限定的な更新。削除・管理・承認系の権限は与えない（docs/07 ガードレール）
    ai = %i[
      view_issues add_issues edit_issues add_issue_notes manage_subtasks manage_issue_relations
      view_issue_watchers view_gantt view_calendar view_time_entries log_time
      view_wiki_pages view_wiki_edits edit_wiki_pages view_files save_queries
    ]
    {
      'PM' => all,
      'メンバー' => member,
      '顧客' => customer,
      'AIエージェント' => ai
    }.each_with_index do |(name, perms), i|
      r = Role.find_or_initialize_by(name: name)
      r.builtin = 0
      r.position = 10 + i
      r.assignable = name != 'AIエージェント'
      r.permissions = perms.select { |p| Redmine::AccessControl.permission(p) }
      r.issues_visibility = 'all'
      r.save!
    end
    log "roles: #{Role.givable.pluck(:name).join(', ')}"
  end

  # ---------------------------------------------------------------- ワークフロー
  # PoC では「トラッカーで使うステータス間は相互に遷移可」とする（承認系のみ PM 限定）
  def workflows!
    roles = Role.givable.where(name: %w[PM メンバー 顧客 AIエージェント]).to_a
    WorkflowTransition.where(tracker_id: Tracker.where(name: TRACKERS.keys).select(:id)).delete_all
    TRACKERS.each do |tname, (_, snames)|
      tracker = Tracker.find_by!(name: tname)
      statuses = snames.map { |n| status(n) }
      roles.each do |role|
        next if role.name == '顧客' && !%w[QA 課題].include?(tname)

        statuses.each do |from|
          statuses.each do |to|
            next if from == to
            # 承認・差戻しへの遷移は PM のみ（AI は承認できない）
            next if %w[承認 差戻し].include?(to.name) && role.name != 'PM'

            WorkflowTransition.create!(role_id: role.id, tracker_id: tracker.id,
                                       old_status_id: from.id, new_status_id: to.id)
          end
          # 新規作成時（old_status_id = 0）の初期ステータス
          WorkflowTransition.create!(role_id: role.id, tracker_id: tracker.id, old_status_id: 0,
                                     new_status_id: tracker.default_status_id)
        end
      end
    end
    log "workflow transitions: #{WorkflowTransition.count}"
  end

  # 既定データ由来で使っていないステータス・ロールを削除
  def cleanup!
    IssueStatus.where.not(name: STATUSES.map(&:first)).each do |s|
      next if Issue.where(status_id: s.id).exists?

      WorkflowTransition.where('old_status_id = :id OR new_status_id = :id', id: s.id).delete_all
      s.destroy
    end
    Role.givable.where(name: %w[管理者 開発者 報告者]).each do |r|
      r.destroy if Member.joins(:member_roles).where(member_roles: { role_id: r.id }).none?
    end
    log "cleanup: statuses=#{IssueStatus.count} roles=#{Role.givable.pluck(:name).join(', ')}"
  end

  # ---------------------------------------------------------------- カスタムフィールド
  PHASES = %w[要件定義 基本設計 詳細設計 製造 単体テスト 結合テスト 総合テスト 受入 移行].freeze

  def issue_cf(name, format, trackers, **opts)
    cf = IssueCustomField.find_or_initialize_by(name: name)
    cf.field_format = format
    cf.is_for_all = true
    cf.is_filter = true
    cf.searchable = format == 'string'
    cf.visible = true
    opts.each { |k, v| cf.send("#{k}=", v) }
    cf.trackers = Tracker.where(name: trackers).to_a
    cf.save!
    cf
  end

  def custom_fields!
    issue_cf('工程', 'list', %w[タスク マイルストーン], possible_values: PHASES)
    issue_cf('検出工程', 'list', %w[不具合 レビュー指摘], possible_values: PHASES)
    issue_cf('混入工程', 'list', %w[不具合], possible_values: PHASES)
    issue_cf('重要度', 'list', %w[不具合 レビュー指摘], possible_values: %w[致命 重大 軽微 改善])
    issue_cf('原因分類', 'list', %w[不具合], possible_values: %w[仕様誤り 設計誤り 実装誤り テスト誤り 環境 その他])
    issue_cf('発生確率', 'list', %w[リスク], possible_values: %w[高 中 低])
    issue_cf('影響度', 'list', %w[リスク], possible_values: %w[高 中 低])
    issue_cf('WBS番号', 'string', %w[タスク マイルストーン], regexp: '\A\d+(\.\d+)*\z', description: 'WBS の並び順・番号（例: 1.2.3）。pm-mcp が採番・維持する')
    issue_cf('実績開始日', 'date', %w[タスク])
    issue_cf('実績終了日', 'date', %w[タスク])
    issue_cf('成果物', 'string', %w[タスク])
    issue_cf('実施日', 'date', %w[テスト実績])
    %w[予定数 実施数 OK数 NG数].each { |n| issue_cf(n, 'int', %w[テスト実績]) }
    issue_cf('対象ページ', 'string', %w[文書承認], description: '承認対象の Wiki ページ名と版（例: プロジェクト計画書@3）')

    {
      '予定不具合数' => 'int', '目標バグ密度' => 'float', '規模KLOC' => 'float', '予定テスト件数' => 'int'
    }.each do |name, fmt|
      cf = VersionCustomField.find_or_initialize_by(name: name)
      cf.field_format = fmt
      cf.save!
    end
    cf = ProjectCustomField.find_or_initialize_by(name: '予算工数')
    cf.field_format = 'float'
    cf.save!
    log "custom fields: issue=#{IssueCustomField.count} version=#{VersionCustomField.count} project=#{ProjectCustomField.count}"
  end

  # ---------------------------------------------------------------- ユーザー
  def users!
    if (pw = ENV['REDMINE_ADMIN_PASSWORD']).present?
      admin = User.find_by!(login: 'admin')
      admin.password = admin.password_confirmation = pw
      admin.must_change_passwd = false
      admin.save!
      log 'admin password set'
    end

    ai = User.find_or_initialize_by(login: 'ai-agent')
    if ai.new_record?
      ai.firstname = 'エージェント'
      ai.lastname = 'AI'
      ai.mail = 'ai-agent@example.invalid'
      ai.password = ai.password_confirmation = SecureRandom.base58(32)
      ai.status = User::STATUS_ACTIVE
      ai.save!
    end
    log "ai-agent user id=#{ai.id}（API キーは Redmine 画面の個人設定、または REST で発行）"
  end

  def run!
    ActiveRecord::Base.transaction do
      settings!
      default_data!
      statuses!
      trackers!
      roles!
      workflows!
      cleanup!
      custom_fields!
      users!
    end
    log 'done'
  end
end

PmSeed.run!
