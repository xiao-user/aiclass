CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('teacher', 'student', 'admin')),
  school_id TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  created_at BIGINT NOT NULL
);

CREATE TABLE IF NOT EXISTS refresh_tokens (
  token_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at BIGINT NOT NULL,
  revoked BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens(user_id);

CREATE TABLE IF NOT EXISTS classes (
  id TEXT PRIMARY KEY,
  school_id TEXT NOT NULL,
  grade TEXT NOT NULL,
  name TEXT NOT NULL,
  teacher_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at BIGINT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_classes_teacher ON classes(teacher_id);

CREATE TABLE IF NOT EXISTS class_members (
  class_id TEXT NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seat TEXT NOT NULL,
  display_name TEXT NOT NULL,
  PRIMARY KEY (class_id, user_id),
  UNIQUE (class_id, seat)
);

CREATE INDEX IF NOT EXISTS idx_class_members_user ON class_members(user_id);

CREATE TABLE IF NOT EXISTS prepared_folders (
  id TEXT PRIMARY KEY,
  teacher_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  module TEXT NOT NULL CHECK (module IN ('quiz', 'interactive')),
  subject TEXT NOT NULL,
  name TEXT NOT NULL,
  drafts_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  allow_change BOOLEAN NOT NULL DEFAULT TRUE,
  timer_seconds INTEGER,
  revision INTEGER NOT NULL DEFAULT 1,
  updated_at BIGINT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_prepared_teacher_module ON prepared_folders(teacher_id, module, updated_at DESC);

CREATE TABLE IF NOT EXISTS rooms (
  id TEXT PRIMARY KEY,
  class_id TEXT NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  teacher_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  join_code TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('live', 'ended')),
  auto_admit BOOLEAN NOT NULL DEFAULT TRUE,
  focus_mode TEXT NOT NULL DEFAULT 'free',
  focus_message TEXT,
  timer_ends_at BIGINT,
  timer_label TEXT,
  screen_frame_url TEXT,
  screen_mode TEXT NOT NULL DEFAULT 'none',
  seq INTEGER NOT NULL DEFAULT 0,
  started_at BIGINT NOT NULL,
  ended_at BIGINT
);

CREATE INDEX IF NOT EXISTS idx_rooms_live_code ON rooms(join_code) WHERE status = 'live';
CREATE INDEX IF NOT EXISTS idx_rooms_class_live ON rooms(class_id) WHERE status = 'live';

CREATE TABLE IF NOT EXISTS room_items (
  id TEXT PRIMARY KEY,
  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  set_id TEXT,
  exercise_title TEXT,
  module TEXT NOT NULL CHECK (module IN ('quiz', 'interactive')),
  kind TEXT NOT NULL,
  stem TEXT NOT NULL,
  options_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  figure_urls_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  status TEXT NOT NULL CHECK (status IN ('open', 'closed', 'revealed', 'voided')),
  allow_change BOOLEAN NOT NULL DEFAULT TRUE,
  key_json JSONB NOT NULL,
  opened_at BIGINT NOT NULL,
  timer_ends_at BIGINT
);

CREATE INDEX IF NOT EXISTS idx_room_items_room ON room_items(room_id, opened_at);

CREATE TABLE IF NOT EXISTS submissions (
  id TEXT PRIMARY KEY,
  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  item_id TEXT NOT NULL REFERENCES room_items(id) ON DELETE CASCADE,
  student_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seat TEXT NOT NULL,
  client_msg_id TEXT NOT NULL,
  answer_json JSONB NOT NULL,
  is_correct BOOLEAN,
  is_late BOOLEAN NOT NULL DEFAULT FALSE,
  submitted_at BIGINT NOT NULL,
  UNIQUE (room_id, item_id, student_id),
  UNIQUE (room_id, student_id, client_msg_id)
);

CREATE INDEX IF NOT EXISTS idx_submissions_room_item ON submissions(room_id, item_id);

CREATE TABLE IF NOT EXISTS room_events (
  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  seq INTEGER NOT NULL,
  type TEXT NOT NULL,
  payload_json JSONB NOT NULL,
  created_at BIGINT NOT NULL,
  PRIMARY KEY (room_id, seq)
);
