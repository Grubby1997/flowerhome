/// 数据库表结构定义。
///
/// 15 张表，与需求文档 V3.4 第 7 章一致。V1.0 单机版虽然只用到其中一部分，
/// 但全部建出来，因为共享版（V1.5）的数据结构必须现在就预留。
///
/// 三条贯穿所有表的约定：
/// 1. 主键统一用 17 位时间戳编号（TEXT），不用 UUID、不用自增整数；
/// 2. 所有业务表带 family_id，单机版固定填 'local'，与"谁做的"（member_id）区分；
/// 3. 删除统一用 deleted_flag（Y/N），不物理删除，便于将来把删除动作同步给其他设备。
class Schema {
  Schema._();

  /// 单机版家庭空间标识。V1.5 接入云端后替换为真实 family id。
  static const String localFamilyId = 'local';

  /// 单机版本地用户 id，与 app_user 表中的初始记录对应。
  static const String localUserId = '0001';

  static const int version = 6;

  /// 建表语句，按依赖顺序排列。
  static const List<String> createStatements = [
    // ---------- 用户与家庭 ----------
    '''
CREATE TABLE app_user (
  id            TEXT PRIMARY KEY,
  name_en       TEXT NOT NULL,
  name_cn       TEXT NOT NULL,
  avatar_path   TEXT,
  created_at    TEXT NOT NULL,
  updated_at    TEXT NOT NULL,
  deleted_flag  CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    '''
CREATE TABLE family (
  id            TEXT PRIMARY KEY,
  name          TEXT NOT NULL,
  cover_path    TEXT,
  owner_id      TEXT,
  storage_used  INTEGER NOT NULL DEFAULT 0,
  created_at    TEXT NOT NULL,
  updated_at    TEXT NOT NULL,
  deleted_flag  CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    '''
CREATE TABLE family_member (
  id             TEXT PRIMARY KEY,
  family_id      TEXT NOT NULL,
  user_id        TEXT NOT NULL,
  nickname       TEXT NOT NULL,
  avatar         TEXT,
  role           TEXT NOT NULL DEFAULT 'owner',
  joined_at      TEXT NOT NULL,
  last_active_at TEXT,
  status         TEXT NOT NULL DEFAULT 'active',
  deleted_flag   CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    '''
CREATE TABLE invite_code (
  code        TEXT PRIMARY KEY,
  family_id   TEXT NOT NULL,
  created_by  TEXT,
  expires_at  TEXT NOT NULL,
  used_count  INTEGER NOT NULL DEFAULT 0,
  max_use     INTEGER NOT NULL DEFAULT 5,
  status      TEXT NOT NULL DEFAULT 'active',
  created_at  TEXT NOT NULL
)
''',

    // ---------- 每花独立提醒 ----------
    '''
CREATE TABLE plant_reminder (
  id           TEXT PRIMARY KEY,
  family_id    TEXT NOT NULL,
  plant_id     TEXT NOT NULL,
  hour         INTEGER NOT NULL,
  minute       INTEGER NOT NULL,
  enabled      INTEGER NOT NULL DEFAULT 1,
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_flag CHAR(1) NOT NULL DEFAULT 'N'
)
''',

    // ---------- 位置 ----------
    '''
CREATE TABLE location (
  id           TEXT PRIMARY KEY,
  family_id    TEXT NOT NULL,
  room         TEXT NOT NULL,
  zone         TEXT,
  light_level  TEXT,
  sort_order   INTEGER NOT NULL DEFAULT 0,
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL,
  deleted_flag CHAR(1) NOT NULL DEFAULT 'N'
)
''',

    // ---------- 品种模板 ----------
    '''
CREATE TABLE species_template (
  id                      TEXT PRIMARY KEY,
  name                    TEXT NOT NULL,
  alias                   TEXT,
  category                TEXT,
  light_pref              TEXT,
  temp_min                INTEGER,
  temp_max                INTEGER,
  humidity_min            INTEGER,
  humidity_max            INTEGER,
  water_pref              TEXT,
  soil_interval_days      INTEGER,
  hydro_interval_days     INTEGER,
  nutrient_interval_days  INTEGER,
  nutrient_ratio          TEXT,
  habits_json             TEXT,
  tips                    TEXT,
  is_builtin              INTEGER NOT NULL DEFAULT 1,
  family_id               TEXT,
  created_at              TEXT NOT NULL,
  updated_at              TEXT NOT NULL,
  deleted_flag            CHAR(1) NOT NULL DEFAULT 'N'
)
''',

    // ---------- 花株 ----------
    '''
CREATE TABLE plant (
  id             TEXT PRIMARY KEY,
  family_id      TEXT NOT NULL,
  name           TEXT NOT NULL,
  species_id     TEXT,
  location_id    TEXT,
  medium         TEXT NOT NULL DEFAULT 'soil',
  light_pref     TEXT,
  water_pref     TEXT,
  temp_min       INTEGER,
  temp_max       INTEGER,
  humidity_min   INTEGER,
  humidity_max   INTEGER,
  toxicity       INTEGER NOT NULL DEFAULT 0,
  description    TEXT,
  note           TEXT,
  cover_photo_id TEXT,
  sort_order     INTEGER NOT NULL DEFAULT 0,
  status         TEXT NOT NULL DEFAULT 'active',
  version        INTEGER NOT NULL DEFAULT 1,
  created_at     TEXT NOT NULL,
  updated_at     TEXT NOT NULL,
  deleted_flag   CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    'CREATE INDEX idx_plant_family ON plant(family_id, deleted_flag)',

    // ---------- 周期规则 ----------
    '''
CREATE TABLE care_schedule (
  id                    TEXT PRIMARY KEY,
  family_id             TEXT NOT NULL,
  plant_id              TEXT NOT NULL,
  task_type             TEXT NOT NULL,
  enabled               INTEGER NOT NULL DEFAULT 1,
  interval_days         INTEGER NOT NULL,
  sort_order            INTEGER NOT NULL DEFAULT 0,
  base_mode             TEXT NOT NULL DEFAULT 'rolling',
  fixed_weekday         INTEGER,
  first_due_at          TEXT NOT NULL,
  last_done_at          TEXT,
  window_start          TEXT NOT NULL DEFAULT '08:00',
  window_end            TEXT NOT NULL DEFAULT '21:00',
  overdue_l1_days       INTEGER NOT NULL DEFAULT 1,
  overdue_l2_days       INTEGER NOT NULL DEFAULT 3,
  default_assignee      TEXT,
  season_interval_json  TEXT,
  note                  TEXT,
  version               INTEGER NOT NULL DEFAULT 1,
  created_at            TEXT NOT NULL,
  updated_at            TEXT NOT NULL,
  deleted_flag          CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    'CREATE INDEX idx_schedule_plant ON care_schedule(plant_id, enabled)',

    // ---------- 任务 ----------
    '''
CREATE TABLE care_task (
  id                TEXT PRIMARY KEY,
  family_id         TEXT NOT NULL,
  schedule_id       TEXT NOT NULL,
  plant_id          TEXT NOT NULL,
  task_type         TEXT NOT NULL,
  due_at            TEXT NOT NULL,
  status            TEXT NOT NULL DEFAULT 'pending',
  assignee_id       TEXT,
  assign_note       TEXT,
  claimed_by        TEXT,
  completed_by      TEXT,
  notified_level    INTEGER NOT NULL DEFAULT 0,
  last_notified_at  TEXT,
  snooze_until      TEXT,
  skip_reason       TEXT,
  version           INTEGER NOT NULL DEFAULT 1,
  created_at        TEXT NOT NULL,
  updated_at        TEXT NOT NULL,
  deleted_flag      CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    'CREATE INDEX idx_task_due ON care_task(family_id, status, due_at)',
    'CREATE INDEX idx_task_plant ON care_task(plant_id, due_at)',

    // ---------- 养护记录 ----------
    '''
CREATE TABLE care_log (
  id            TEXT PRIMARY KEY,
  family_id     TEXT NOT NULL,
  plant_id      TEXT NOT NULL,
  task_id       TEXT,
  task_type     TEXT NOT NULL,
  done_at       TEXT NOT NULL,
  member_id     TEXT NOT NULL,
  amount_value  REAL,
  amount_unit   TEXT,
  dilution      TEXT,
  note          TEXT,
  photo_id      TEXT,
  is_backfill   INTEGER NOT NULL DEFAULT 0,
  client_op_id  TEXT,
  created_at    TEXT NOT NULL,
  deleted_flag  CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    'CREATE INDEX idx_log_plant ON care_log(plant_id, done_at)',
    'CREATE INDEX idx_log_member ON care_log(member_id, done_at)',

    // ---------- 照片 ----------
    '''
CREATE TABLE photo (
  id             TEXT PRIMARY KEY,
  family_id      TEXT NOT NULL,
  plant_id       TEXT NOT NULL,
  log_id         TEXT,
  storage_path   TEXT NOT NULL,
  thumb_path     TEXT NOT NULL,
  taken_at       TEXT NOT NULL,
  uploader_id    TEXT NOT NULL,
  width          INTEGER NOT NULL DEFAULT 0,
  height         INTEGER NOT NULL DEFAULT 0,
  size_bytes     INTEGER NOT NULL DEFAULT 0,
  original_name  TEXT,
  file_hash      TEXT,
  status         TEXT NOT NULL DEFAULT 'ready',
  created_at     TEXT NOT NULL,
  updated_at     TEXT NOT NULL,
  deleted_flag   CHAR(1) NOT NULL DEFAULT 'N'
)
''',
    'CREATE INDEX idx_photo_plant ON photo(plant_id, taken_at)',

    // ---------- 本地辅助表 ----------
    '''
CREATE TABLE app_setting (
  key    TEXT PRIMARY KEY,
  value  TEXT
)
''',
    '''
CREATE TABLE sync_state (
  table_name         TEXT PRIMARY KEY,
  cursor_updated_at  TEXT,
  pending_count      INTEGER NOT NULL DEFAULT 0,
  last_sync_at       TEXT,
  last_error         TEXT
)
''',
    '''
CREATE TABLE sync_outbox (
  client_op_id  TEXT PRIMARY KEY,
  table_name    TEXT NOT NULL,
  op            TEXT NOT NULL,
  payload_json  TEXT,
  created_at    TEXT NOT NULL,
  retry_count   INTEGER NOT NULL DEFAULT 0,
  status        TEXT NOT NULL DEFAULT 'pending'
)
''',
    '''
CREATE TABLE schema_version (
  id          INTEGER PRIMARY KEY,
  version     INTEGER NOT NULL,
  applied_at  TEXT NOT NULL
)
''',
  ];

  /// 单机版首次启动时写入的初始数据。
  static const String seedFamily =
      "INSERT INTO family (id, name, created_at, updated_at, deleted_flag) "
      "VALUES ('local', '我的花房', :now, :now, 'N')";

  static const String seedUser =
      "INSERT INTO app_user (id, name_en, name_cn, created_at, updated_at, deleted_flag) "
      "VALUES ('0001', 'ChengBiao', '程彪', :now, :now, 'N')";

  /// 业务表清单，用于开发状态页统计。
  static const List<String> businessTables = [
    'app_user',
    'family',
    'family_member',
    'plant',
    'species_template',
    'care_schedule',
    'care_task',
    'care_log',
    'photo',
    'location',
  ];
}
