# frozen_string_literal: true

# 架空プロジェクトのデモデータを生成する（社外秘を含まない。名前・内容はすべて架空）。
# 不具合曲線・EVM のデモのため、作成日時・変更履歴（ジャーナル）を過去日付で作る必要があり、
# REST API ではなく rails runner で実行する。
#
#   bin/rails runner -e production pm_seed/demo.rb
#
# 環境変数:
#   DEMO_RESET=1   既存のデモプロジェクトを削除して作り直す
#   DEMO_TODAY     基準日（YYYY-MM-DD）。未指定なら今日

module PmDemo
  module_function

  PROJECT_ID = 'demo-inventory'
  RNG = Random.new(20_261_213)

  def log(msg) = puts("[demo] #{msg}")
  def today = (@today ||= ENV['DEMO_TODAY'].present? ? Date.parse(ENV['DEMO_TODAY']) : Date.current)
  def t0 = (@t0 ||= today - 98) # プロジェクト開始日（14 週間前）
  def d(offset) = t0 + offset
  def at(date, hour = 10) = Time.zone.local(date.year, date.month, date.day, hour, RNG.rand(0..59))
  def weekday?(date) = !date.saturday? && !date.sunday?
  def cf(name, klass = IssueCustomField) = klass.find_by!(name: name)
  def status(name) = IssueStatus.find_by!(name: name)
  def tracker(name) = Tracker.find_by!(name: name)

  # ------------------------------------------------------------------ ユーザー・プロジェクト
  USERS = [
    # login, 姓, 名, ロール
    ['tanaka',   '田中', '一郎', 'PM'],
    ['sato',     '佐藤', '花子', 'メンバー'],
    ['suzuki',   '鈴木', '健',   'メンバー'],
    ['takahashi', '高橋', '美咲', 'メンバー'],
    ['ito',      '伊藤', '翔',   'メンバー'],
    ['watanabe', '渡辺', '直子', '顧客']
  ].freeze

  def users!
    @users = USERS.to_h do |login, last, first, _|
      u = User.find_or_initialize_by(login: login)
      if u.new_record?
        u.lastname = last
        u.firstname = first
        u.mail = "#{login}@example.invalid"
        u.password = u.password_confirmation = SecureRandom.base58(24)
        u.language = 'ja'
        u.save!
      end
      [login, u]
    end
    @users['ai-agent'] = User.find_by!(login: 'ai-agent')
  end

  def u(login) = @users.fetch(login)
  def pm = u('tanaka')

  def project!
    if (old = Project.find_by(identifier: PROJECT_ID))
      raise "デモプロジェクトが既にあります。作り直す場合は DEMO_RESET=1" unless ENV['DEMO_RESET'] == '1'

      old.destroy
      log 'reset: destroyed existing demo project'
    end
    @project = Project.create!(
      name: '【架空】在庫管理システム刷新', identifier: PROJECT_ID, is_public: false,
      description: 'デモ用の架空プロジェクト。倉庫の入出庫・在庫照会・棚卸・帳票・外部連携を刷新する。',
      enabled_module_names: %w[issue_tracking time_tracking wiki files gantt calendar],
      tracker_ids: Tracker.pluck(:id),
      issue_custom_field_ids: IssueCustomField.pluck(:id)
    )
    @project.custom_field_values = { cf('予算工数', ProjectCustomField).id.to_s => '2400' }
    @project.save!
    @project.update_columns(created_on: at(t0, 9))

    (USERS.map { |login, *, role| [login, role] } + [['ai-agent', 'AIエージェント']]).each do |login, role|
      Member.create!(project: @project, principal: u(login), role_ids: [Role.find_by!(name: role).id])
    end
    @categories = %w[入出庫 在庫照会 棚卸 帳票 外部IF 共通].to_h { |n| [n, IssueCategory.create!(project: @project, name: n)] }
    log "project #{@project.identifier} (start #{t0}, today #{today})"
  end

  # ------------------------------------------------------------------ バージョン（工程）
  PHASES = [
    # key, 名前, 開始, 終了, 工程CF
    [:basic,  '要件定義・基本設計', 0, 20, '基本設計'],
    [:detail, '詳細設計', 21, 41, '詳細設計'],
    [:build,  '製造・単体テスト', 42, 69, '製造'],
    [:it,     '結合テスト', 70, 90, '結合テスト'],
    [:st,     '総合テスト', 91, 118, '総合テスト'],
    [:accept, '受入・移行', 119, 133, '受入']
  ].freeze

  def versions!
    @versions = PHASES.to_h do |key, name, _s, e, _|
      [key, Version.create!(project: @project, name: name, effective_date: d(e), status: 'open')]
    end
    set_version_cf(:it, '予定不具合数' => 60, '目標バグ密度' => 2.4, '規模KLOC' => 25, '予定テスト件数' => 400)
    set_version_cf(:st, '予定不具合数' => 30, '目標バグ密度' => 1.2, '規模KLOC' => 25, '予定テスト件数' => 250)
  end

  def set_version_cf(key, values)
    v = @versions[key]
    v.custom_field_values = values.to_h { |n, val| [cf(n, VersionCustomField).id.to_s, val.to_s] }
    v.save!
  end

  # ------------------------------------------------------------------ チケット操作（日時を過去にする）
  def create_issue(attrs, created:, author: pm, cfs: {})
    issue = Issue.new(project: @project, author: author, **attrs)
    issue.custom_field_values = cfs.to_h { |n, v| [cf(n).id.to_s, v.to_s] } if cfs.any?
    issue.save!
    set_times(issue, created_on: at(created, 9), updated_on: at(created, 9))
    issue
  end

  # 変更を 1 件のジャーナルとして記録し、日時を過去に書き換える
  def change(issue, user, date, notes: nil, hour: 17, **attrs)
    issue.reload
    issue.init_journal(user, notes)
    attrs.each { |k, v| issue.send("#{k}=", v) }
    issue.save!
    time = at(date, hour)
    issue.journals.order(:id).last&.update_columns(created_on: time)
    set_times(issue, updated_on: time)
    set_times(issue, closed_on: time) if attrs.key?(:status) && issue.status.is_closed?
    issue
  end

  # update_columns は lock_version 条件付きで 0 件更新になることがあるため update_all を使う
  def set_times(issue, **cols)
    Issue.where(id: issue.id).update_all(cols)
  end

  def log_time(issue, user, from, to, hours)
    days = (from..[to, today - 1].min).select { |dd| weekday?(dd) }
    return if days.empty?

    per = (hours / days.size.to_f).round(2)
    activity = TimeEntryActivity.find_by(name: issue_activity(issue)) || TimeEntryActivity.first
    days.each do |dd|
      TimeEntry.create!(project: @project, issue: issue, user: user, author: user, spent_on: dd,
                        hours: per, activity: activity, comments: '作業')
    end
  end

  def issue_activity(issue)
    case issue.custom_field_value(cf('工程'))
    when '基本設計', '詳細設計' then '設計'
    when '製造', '単体テスト' then '製造'
    when '結合テスト', '総合テスト', '受入' then 'テスト'
    else '管理'
    end
  end

  # ------------------------------------------------------------------ WBS
  # [WBS番号, 件名, 担当, 開始offset, 期日offset, 予定工数, 実績係数, 遅延日数(完了の遅れ)]
  WBS = {
    basic: ['1', '要件定義・基本設計', [
      ['1.1', '業務要件整理', 'tanaka', 0, 7, 40, 1.0, 0],
      ['1.2', '画面設計', 'sato', 3, 15, 80, 1.1, 0],
      ['1.3', '外部IF設計', 'ito', 5, 15, 48, 1.0, 0],
      ['1.4', '基本設計レビュー', 'tanaka', 16, 20, 24, 1.2, 1]
    ]],
    detail: ['2', '詳細設計', [
      ['2.1', '入出庫機能 詳細設計', 'sato', 21, 33, 72, 1.0, 0],
      ['2.2', '在庫照会 詳細設計', 'suzuki', 21, 31, 56, 0.9, 0],
      ['2.3', '棚卸 詳細設計', 'takahashi', 23, 35, 64, 1.3, 3],
      ['2.4', '帳票 詳細設計', 'ito', 25, 35, 40, 1.0, 0],
      ['2.5', '詳細設計レビュー', 'tanaka', 36, 41, 32, 1.1, 0]
    ]],
    build: ['3', '製造・単体テスト', [
      ['3.1', '入出庫機能 製造', 'sato', 42, 60, 160, 1.1, 0],
      ['3.2', '在庫照会 製造', 'suzuki', 42, 56, 120, 0.95, 0],
      ['3.3', '棚卸 製造', 'takahashi', 44, 62, 140, 1.35, 5],
      ['3.4', '帳票 製造', 'ito', 46, 60, 96, 1.0, 0],
      ['3.5', '外部IF 製造', 'ito', 52, 64, 72, 1.2, 2],
      ['3.6', '単体テスト', 'suzuki', 58, 69, 120, 1.1, 0]
    ]],
    it: ['4', '結合テスト', [
      ['4.1', '結合テスト仕様作成', 'takahashi', 56, 72, 80, 1.0, 0],
      ['4.2', '結合テスト実施', 'suzuki', 70, 88, 160, 1.15, 2],
      ['4.3', '不具合修正（結合）', 'sato', 72, 90, 120, 1.25, 3]
    ]],
    st: ['5', '総合テスト', [
      ['5.1', '総合テスト仕様作成', 'takahashi', 84, 95, 64, 1.0, 0],
      ['5.2', '総合テスト実施', 'suzuki', 91, 112, 160, nil, nil],
      ['5.3', '性能テスト', 'ito', 95, 110, 64, nil, nil],
      ['5.4', '不具合修正（総合）', 'sato', 93, 118, 96, nil, nil]
    ]],
    accept: ['6', '受入・移行', [
      ['6.1', '受入テスト支援', 'tanaka', 119, 128, 40, nil, nil],
      ['6.2', 'データ移行リハーサル', 'ito', 112, 124, 48, nil, nil],
      ['6.3', '本番移行', 'ito', 130, 133, 24, nil, nil],
      ['6.4', '運用引継ぎ', 'takahashi', 126, 133, 32, nil, nil]
    ]]
  }.freeze

  # 進行中タスクの現在進捗（遅れ気味の 5.3 を作る）
  IN_PROGRESS = { '5.2' => 50, '5.3' => 20, '5.4' => 40, '6.2' => 0 }.freeze

  def wbs!
    task = tracker('タスク')
    @tasks = {}
    WBS.each do |phase, (no, title, leaves)|
      phase_def = PHASES.find { |p| p[0] == phase }
      parent = create_issue({ tracker: task, subject: title, fixed_version: @versions[phase],
                              assigned_to: pm, status: status('新規') },
                            created: t0, cfs: { 'WBS番号' => no, '工程' => phase_def[4] })
      leaves.each do |wno, subject, who, s, e, est, factor, delay|
        issue = create_issue({ tracker: task, subject: subject, parent_issue_id: parent.id,
                               fixed_version: @versions[phase], assigned_to: u(who),
                               start_date: d(s), due_date: d(e), estimated_hours: est,
                               category: category_for(subject), status: status('新規') },
                             created: t0 + [s - 7, 0].max,
                             cfs: { 'WBS番号' => wno, '工程' => phase_def[4] })
        @tasks[wno] = issue
        simulate_task(issue, u(who), d(s), d(e), est, factor, delay, wno)
      end
    end
    # データ品質点検のデモ用に「抜け漏れ」を仕込む
    create_issue({ tracker: task, subject: '運用手順書作成', parent_issue_id: @tasks['6.4'].parent_id,
                   fixed_version: @versions[:accept], estimated_hours: 24, status: status('新規') },
                 created: today - 10, cfs: { '工程' => '受入' }) # 担当なし・期日なし・WBS番号なし
    log "tasks: #{@tasks.size + 7}"
  end

  def category_for(subject)
    @categories.find { |name, _| subject.include?(name) }&.last
  end

  def simulate_task(issue, user, start, due, est, factor, delay, wno)
    if factor # 完了済み
      finish = due + delay
      mid = start + ((finish - start) / 2)
      change(issue, user, start, status: status('対応中'), done_ratio: 10,
             custom_field_values: { cf('実績開始日').id.to_s => start.to_s })
      change(issue, user, mid, done_ratio: 50)
      change(issue, user, finish, status: status('完了'), done_ratio: 100,
             custom_field_values: { cf('実績終了日').id.to_s => finish.to_s })
      log_time(issue, user, start, finish, est * factor)
    elsif (ratio = IN_PROGRESS[wno]) && start <= today
      change(issue, user, start, status: status('対応中'), done_ratio: 10,
             custom_field_values: { cf('実績開始日').id.to_s => start.to_s })
      change(issue, user, today - 2, done_ratio: ratio) if ratio > 10
      elapsed = (today - start).to_f / (due - start)
      log_time(issue, user, start, today - 1, est * [elapsed, 1].min * 1.1)
    end
  end

  # ------------------------------------------------------------------ 不具合
  SYMPTOMS = [
    '登録時にエラーになる', '数量の合計が一致しない', '一覧の並び順が仕様と異なる', '入力チェックが効かない',
    '日付の境界値で例外が発生する', '帳票の桁があふれる', 'CSV 出力の文字化け', '権限のないユーザーが操作できる',
    '検索結果が 0 件になる', '更新後に画面が再表示されない', '連携ファイルの形式誤り', 'タイムアウトが発生する'
  ].freeze
  FUNCS = %w[入出庫 在庫照会 棚卸 帳票 外部IF].freeze
  DEVS = %w[sato suzuki takahashi ito].freeze

  # ゴンペルツ曲線に沿った累積件数で検出日を作る（収束していく形）
  def gompertz_days(total, days, b: 4.0, c: 0.25)
    cum = ->(t) { total * Math.exp(-b * Math.exp(-c * t)) }
    prev = 0
    result = []
    (0...days).each do |i|
      n = cum.call(i + 1).round
      (n - prev).times { result << i }
      prev = n
    end
    result
  end

  def bugs!
    bug = tracker('不具合')
    @bug_count = 0
    [[:it, 70, 21, 58, 0.2], [:st, 91, (today - d(91)).to_i + 1, 30, 0.22]].each do |phase, start, days, total, c|
      gompertz_days(total, [days, 1].max, c: c).each do |off|
        found = d(start) + off
        found += 1 until weekday?(found)
        next if found > today

        create_bug(bug, phase, found)
      end
    end
    log "bugs: #{@bug_count}"
  end

  def create_bug(bug, phase, found)
    func = FUNCS.sample(random: RNG)
    dev = DEVS.sample(random: RNG)
    tester = phase == :it ? u('suzuki') : u('takahashi')
    severity = RNG.rand < 0.08 ? '致命' : (RNG.rand < 0.3 ? '重大' : (RNG.rand < 0.85 ? '軽微' : '改善'))
    inject = RNG.rand < 0.5 ? '製造' : (RNG.rand < 0.7 ? '詳細設計' : '基本設計')
    cause = { '製造' => '実装誤り', '詳細設計' => '設計誤り', '基本設計' => '仕様誤り' }[inject]
    cause = 'テスト誤り' if RNG.rand < 0.05
    issue = create_issue({ tracker: bug, subject: "#{func}: #{SYMPTOMS.sample(random: RNG)}",
                           fixed_version: @versions[phase], assigned_to: u(dev), category: @categories[func],
                           priority: IssuePriority.default, status: status('新規') },
                         created: found, author: tester,
                         cfs: { '重要度' => severity, '検出工程' => phase == :it ? '結合テスト' : '総合テスト',
                                '混入工程' => inject, '原因分類' => cause })
    @bug_count += 1
    fix = found + RNG.rand(1..4)
    verify = fix + RNG.rand(1..3)
    change(issue, u(dev), found + 1, status: status('修正中')) if found + 1 <= today
    change(issue, u(dev), fix, status: status('修正完了'), notes: '修正しました。') if fix <= today
    change(issue, tester, verify, status: status('確認済'), notes: '確認しました。') if verify <= today
  end

  # ------------------------------------------------------------------ テスト実績（日次）
  def test_results!
    tr = tracker('テスト実績')
    [[:it, 70, 90, 400], [:st, 91, 112, 250]].each do |phase, s, e, planned_total|
      days = (d(s)..d(e)).select { |dd| weekday?(dd) }
      per_day = (planned_total / days.size.to_f)
      days.each_with_index do |dd, i|
        break if dd >= today

        planned = (per_day * (i + 1)).round - (per_day * i).round
        lag = phase == :st ? 0.8 : 1.0 # 総合テストは消化が遅れ気味
        executed = (planned * lag * RNG.rand(0.8..1.15)).round
        ng = (executed * RNG.rand(0.03..0.12)).round
        create_issue({ tracker: tr, subject: "#{@versions[phase].name} テスト実績 #{dd}", fixed_version: @versions[phase],
                       assigned_to: u(phase == :it ? 'suzuki' : 'takahashi'), status: status('完了') },
                     created: dd, cfs: { '実施日' => dd, '予定数' => planned, '実施数' => executed,
                                         'OK数' => executed - ng, 'NG数' => ng })
      end
    end
    log 'test results'
  end

  # ------------------------------------------------------------------ 課題・リスク・QA・変更要求・レビュー指摘・マイルストーン
  def others!
    ms = tracker('マイルストーン')
    PHASES.each_with_index do |(key, name, _s, e, phase_cf), i|
      m = create_issue({ tracker: ms, subject: "M#{i + 1} #{name}完了", fixed_version: @versions[key],
                         due_date: d(e), start_date: d(e), assigned_to: pm, status: status('新規') },
                       created: t0, cfs: { 'WBS番号' => "#{i + 1}.9", '工程' => phase_cf })
      change(m, pm, d(e) + 1, status: status('完了')) if d(e) + 1 <= today
    end

    risk = tracker('リスク')
    [
      ['外部連携先の仕様確定が遅れる', '中', '高', :basic, '監視中'],
      ['棚卸機能の要件が複雑で工数超過する', '高', '中', :detail, '顕在化'],
      ['性能要件（在庫照会 3 秒以内）を満たせない', '中', '高', :st, '対応計画済'],
      ['移行データの品質が低い', '中', '中', :accept, '識別'],
      ['キーメンバーの離脱', '低', '高', :basic, '監視中']
    ].each_with_index do |(subj, prob, impact, phase, st), i|
      r = create_issue({ tracker: risk, subject: subj, fixed_version: @versions[phase], assigned_to: pm,
                         status: status('識別') }, created: t0 + 3 + i * 5, cfs: { '発生確率' => prob, '影響度' => impact })
      change(r, pm, t0 + 10 + i * 5, status: status(st), notes: '対応方針を記載') unless st == '識別'
    end

    issue_t = tracker('課題')
    i1 = create_issue({ tracker: issue_t, subject: '棚卸製造の遅延（リスク顕在化）', assigned_to: u('takahashi'),
                        due_date: d(66), status: status('新規') }, created: d(60))
    change(i1, pm, d(67), status: status('完了'), notes: '応援要員を投入し回復')
    create_issue({ tracker: issue_t, subject: '性能テスト環境のデータ量が本番相当に足りない', assigned_to: u('ito'),
                   due_date: today - 3, status: status('対応中') }, created: today - 12) # 期限切れ
    create_issue({ tracker: issue_t, subject: '総合テストのテスト消化が計画より遅れている', assigned_to: pm,
                   due_date: today + 5, status: status('新規') }, created: today - 4)

    qa = tracker('QA')
    [['在庫引当の優先順位（先入先出か）', 20, 26], ['帳票の出力単位（倉庫別か全体か）', 30, 33],
     ['外部IF のエラー時再送回数', 40, nil], ['棚卸差異の承認フロー', 60, 64],
     ['移行対象とする過去データの期間', 85, nil], ['受入テストの合否基準', 100, nil]].each do |subj, c, done|
      q = create_issue({ tracker: qa, subject: subj, assigned_to: u('watanabe'), status: status('新規') },
                       created: d(c), author: pm)
      change(q, u('watanabe'), d(done), status: status('完了'), notes: '回答しました。') if done
    end

    cr = tracker('変更要求')
    c1 = create_issue({ tracker: cr, subject: '在庫照会に CSV ダウンロードを追加', assigned_to: pm, status: status('新規') },
                      created: d(48), author: u('watanabe'))
    change(c1, pm, d(52), status: status('承認'), notes: '工数 16h で受入。製造に追加')
    create_issue({ tracker: cr, subject: '帳票のレイアウト変更', assigned_to: pm, status: status('新規') },
                 created: today - 6, author: u('watanabe'))

    rv = tracker('レビュー指摘')
    [[:basic, '基本設計', 16, 8], [:detail, '詳細設計', 36, 10]].each do |phase, phase_cf, s, n|
      n.times do
        f = d(s + RNG.rand(0..4))
        r = create_issue({ tracker: rv, subject: "#{FUNCS.sample(random: RNG)}: 記載漏れ・不整合の指摘",
                           fixed_version: @versions[phase], assigned_to: u(DEVS.sample(random: RNG)), status: status('新規') },
                         created: f, cfs: { '検出工程' => phase_cf, '重要度' => %w[重大 軽微 軽微 改善].sample(random: RNG) })
        change(r, r.assigned_to, f + 2, status: status('修正完了'))
        change(r, pm, f + 3, status: status('確認済'))
      end
    end
    log 'milestones / risks / issues / QA / change requests / review comments'
  end

  # ------------------------------------------------------------------ Wiki
  def wiki!
    wiki = @project.wiki || Wiki.create!(project: @project, start_page: 'Wiki')
    dir = File.join(__dir__, 'wiki-templates')
    save_page(wiki, 'Wiki', <<~MD, nil)
      # 【架空】在庫管理システム刷新

      デモ用の架空プロジェクト。

      - [[プロジェクト計画書]]
      - テンプレート: #{Dir.children(dir).sort.map { |f| "[[#{File.basename(f, '.md')}]]" }.join(' / ')}
    MD
    Dir.children(dir).sort.each do |f|
      save_page(wiki, File.basename(f, '.md'), File.read(File.join(dir, f)), 'Wiki')
    end
    plan = File.read(File.join(dir, 'テンプレート_プロジェクト計画書.md'))
                .sub("- 背景:\n- 目的:\n- 成功基準:",
                     "- 背景: 現行の在庫管理は表計算ソフトと旧システムの併用で、在庫差異が多い\n" \
                     "- 目的: 入出庫・在庫照会・棚卸を一元化し、在庫差異を削減する\n- 成功基準: 棚卸差異率 0.5% 以下")
    save_page(wiki, 'プロジェクト計画書', plan, 'Wiki')
    log "wiki pages: #{wiki.pages.count}"
  end

  def save_page(wiki, title, text, parent_title)
    page = wiki.find_or_new_page(title)
    page.parent = wiki.find_page(parent_title) if parent_title
    content = page.content || page.build_content
    content.text = text
    content.author = pm
    page.save_with_content(content)
  end

  # ------------------------------------------------------------------ 仕上げ
  def finish!
    PHASES.each do |key, *, e, _|
      Version.where(id: @versions[key].id).update_all(status: 'closed') if d(e) + 7 < today &&
                                                         @versions[key].fixed_issues.open.none?
    end
    log "issues total: #{@project.issues.count}, time entries: #{TimeEntry.where(project: @project).count}"
    log "API key (ai-agent): #{u('ai-agent').api_key}"
    log "API key (tanaka/PM): #{pm.api_key}"
  end

  def run!
    User.current = User.find_by!(login: 'admin')
    # デモ投入中は通知メールを送らない
    Mailer.with_deliveries(false) { ActiveRecord::Base.transaction { build! } }
  end

  def build!
    begin
      users!
      project!
      versions!
      wbs!
      bugs!
      test_results!
      others!
      wiki!
      finish!
    end
  end
end

PmDemo.run!
