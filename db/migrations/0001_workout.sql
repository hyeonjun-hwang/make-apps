-- 0001_workout: workout 앱 테이블 + 기본 종목 시드
-- 모든 행의 user_id = Neon Auth JWT의 sub (text). 기본 종목만 user_id IS NULL.
-- 서버 전용 server_seq는 트리거가 INSERT/UPDATE마다 새 번호를 넣는다(동기화 커서).

CREATE SEQUENCE IF NOT EXISTS workout_server_seq;

CREATE OR REPLACE FUNCTION workout_bump_server_seq() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.server_seq := nextval('workout_server_seq');
  RETURN NEW;
END;
$$;

-- 종목 (기본 + 내가 만든 것)
CREATE TABLE workout_exercises (
  id          uuid PRIMARY KEY,
  user_id     text,
  name        text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 30),
  body_part   text NOT NULL CHECK (body_part IN ('chest','back','legs','shoulders','arms','abs','other')),
  record_type text NOT NULL CHECK (record_type IN ('weight_reps','reps_only')),
  is_hidden   boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  server_seq  bigint NOT NULL DEFAULT 0
);
CREATE INDEX workout_exercises_user_seq_idx ON workout_exercises (user_id, server_seq);

-- 운동 기록 (사용자·날짜당 1개)
CREATE TABLE workout_workouts (
  id           uuid PRIMARY KEY,
  user_id      text NOT NULL,
  workout_date date NOT NULL,
  memo         text CHECK (memo IS NULL OR char_length(memo) <= 1000),
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now(),
  deleted_at   timestamptz,
  server_seq   bigint NOT NULL DEFAULT 0,
  CONSTRAINT workout_workouts_user_date_key UNIQUE (user_id, workout_date)
);
CREATE INDEX workout_workouts_user_seq_idx ON workout_workouts (user_id, server_seq);

-- 운동 기록 속 종목
CREATE TABLE workout_workout_exercises (
  id          uuid PRIMARY KEY,
  user_id     text NOT NULL,
  workout_id  uuid NOT NULL,
  exercise_id uuid NOT NULL,
  position    integer NOT NULL CHECK (position BETWEEN 0 AND 999),
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  server_seq  bigint NOT NULL DEFAULT 0
);
CREATE INDEX workout_workout_exercises_user_seq_idx ON workout_workout_exercises (user_id, server_seq);

-- 세트
CREATE TABLE workout_sets (
  id                  uuid PRIMARY KEY,
  user_id             text NOT NULL,
  workout_exercise_id uuid NOT NULL,
  position            integer NOT NULL CHECK (position BETWEEN 0 AND 999),
  weight_kg           numeric(6,2) CHECK (
                        weight_kg IS NULL OR
                        (weight_kg >= 0 AND weight_kg <= 999.75 AND mod(weight_kg * 4, 1) = 0)
                      ),
  reps                integer CHECK (reps IS NULL OR reps BETWEEN 1 AND 999),
  is_completed        boolean NOT NULL DEFAULT false,
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now(),
  deleted_at          timestamptz,
  server_seq          bigint NOT NULL DEFAULT 0,
  CONSTRAINT workout_sets_completed_needs_reps CHECK (NOT is_completed OR reps IS NOT NULL)
);
CREATE INDEX workout_sets_user_seq_idx ON workout_sets (user_id, server_seq);

CREATE TRIGGER workout_exercises_seq BEFORE INSERT OR UPDATE ON workout_exercises
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();
CREATE TRIGGER workout_workouts_seq BEFORE INSERT OR UPDATE ON workout_workouts
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();
CREATE TRIGGER workout_workout_exercises_seq BEFORE INSERT OR UPDATE ON workout_workout_exercises
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();
CREATE TRIGGER workout_sets_seq BEFORE INSERT OR UPDATE ON workout_sets
  FOR EACH ROW EXECUTE FUNCTION workout_bump_server_seq();

-- 기본 종목 54개 (고정 UUID, 앱 내장 시드와 반드시 같아야 함)
INSERT INTO workout_exercises (id, user_id, name, body_part, record_type, created_at, updated_at) VALUES
  ('e0000000-0000-4000-8000-000000000001', NULL, '벤치프레스',                'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000002', NULL, '인클라인 벤치프레스',        'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000003', NULL, '덤벨 벤치프레스',            'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000004', NULL, '인클라인 덤벨 프레스',       'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000005', NULL, '체스트 프레스 머신',         'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000006', NULL, '펙덱 플라이',                'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000007', NULL, '덤벨 플라이',                'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000008', NULL, '케이블 크로스오버',          'chest',     'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000009', NULL, '딥스',                      'chest',     'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000010', NULL, '푸시업',                    'chest',     'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000011', NULL, '데드리프트',                'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000012', NULL, '랫풀다운',                  'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000013', NULL, '시티드 로우 머신',           'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000014', NULL, '케이블 시티드 로우',         'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000015', NULL, '바벨 로우',                 'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000016', NULL, '덤벨 로우',                 'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000017', NULL, '티바 로우',                 'back',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000018', NULL, '풀업',                      'back',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000019', NULL, '친업',                      'back',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000020', NULL, '백 익스텐션',               'back',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000021', NULL, '바벨 백스쿼트',             'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000022', NULL, '프론트 스쿼트',             'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000023', NULL, '레그 프레스',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000024', NULL, '핵 스쿼트',                 'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000025', NULL, '레그 익스텐션',             'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000026', NULL, '레그 컬',                   'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000027', NULL, '루마니안 데드리프트',        'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000028', NULL, '런지',                      'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000029', NULL, '불가리안 스플릿 스쿼트',     'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000030', NULL, '힙 쓰러스트',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000031', NULL, '힙 어브덕션',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000032', NULL, '카프 레이즈',               'legs',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000033', NULL, '오버헤드 프레스',           'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000034', NULL, '덤벨 숄더 프레스',          'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000035', NULL, '숄더 프레스 머신',          'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000036', NULL, '사이드 레터럴 레이즈',      'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000037', NULL, '프론트 레이즈',             'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000038', NULL, '리어 델트 플라이',          'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000039', NULL, '페이스 풀',                 'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000040', NULL, '업라이트 로우',             'shoulders', 'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000041', NULL, '바벨 컬',                   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000042', NULL, '덤벨 컬',                   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000043', NULL, '해머 컬',                   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000044', NULL, '케이블 컬',                 'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000045', NULL, '트라이셉스 푸시다운',        'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000046', NULL, '오버헤드 트라이셉스 익스텐션', 'arms',    'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000047', NULL, '라잉 트라이셉스 익스텐션',   'arms',      'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000048', NULL, '벤치 딥스',                 'arms',      'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000049', NULL, '크런치',                    'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000050', NULL, '케이블 크런치',             'abs',       'weight_reps', '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000051', NULL, '레그 레이즈',               'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000052', NULL, '행잉 레그 레이즈',          'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000053', NULL, '러시안 트위스트',           'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z'),
  ('e0000000-0000-4000-8000-000000000054', NULL, '앱 롤아웃',                 'abs',       'reps_only',   '2026-11-02T00:00:00Z', '2026-11-02T00:00:00Z')
ON CONFLICT (id) DO NOTHING;
