-- ═══════════════════════════════════════════════════════════════════════
-- Task Planner — Supabase Schema
-- Запусти этот файл в Supabase Dashboard → SQL Editor → New query
-- ═══════════════════════════════════════════════════════════════════════

-- Расширение для gen_random_bytes (обычно уже включено)
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ─── Таблицы ─────────────────────────────────────────────────────────────────

-- Воркспейсы (по одному на пользователя/устройство)
CREATE TABLE IF NOT EXISTS workspaces (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  access_token TEXT UNIQUE NOT NULL,
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

-- Задачи
CREATE TABLE IF NOT EXISTS tasks (
  id           TEXT PRIMARY KEY,           -- UUID из клиента
  workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
  title        TEXT NOT NULL,
  description  TEXT NOT NULL DEFAULT '',
  date         TEXT NOT NULL,              -- YYYY-MM-DD
  time         TEXT NOT NULL DEFAULT '',
  priority     TEXT NOT NULL DEFAULT 'medium'
                 CHECK (priority IN ('high','medium','low')),
  status       TEXT NOT NULL DEFAULT 'active'
                 CHECK (status IN ('active','completed')),
  deleted      BOOLEAN NOT NULL DEFAULT false,
  updated_at   TIMESTAMPTZ DEFAULT NOW()
);

-- Привычки (глобальный список воркспейса)
CREATE TABLE IF NOT EXISTS habits (
  id           TEXT PRIMARY KEY,
  workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
  title        TEXT NOT NULL,
  deleted      BOOLEAN NOT NULL DEFAULT false,
  updated_at   TIMESTAMPTZ DEFAULT NOW()
);

-- Выполнение привычек по дням
-- id = workspaceId_habitId_date  (клиент формирует ключ)
CREATE TABLE IF NOT EXISTS habit_completions (
  id           TEXT PRIMARY KEY,
  workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
  habit_id     TEXT NOT NULL,
  date         TEXT NOT NULL,              -- YYYY-MM-DD
  completed    BOOLEAN NOT NULL DEFAULT true
);

-- Трекер воды по дням
-- id = workspaceId_date  (клиент формирует ключ)
CREATE TABLE IF NOT EXISTS water_tracking (
  id           TEXT PRIMARY KEY,
  workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
  date         TEXT NOT NULL,              -- YYYY-MM-DD
  amount       INTEGER NOT NULL DEFAULT 0
);

-- ─── Row Level Security ───────────────────────────────────────────────────────

ALTER TABLE workspaces        ENABLE ROW LEVEL SECURITY;
ALTER TABLE tasks              ENABLE ROW LEVEL SECURITY;
ALTER TABLE habits             ENABLE ROW LEVEL SECURITY;
ALTER TABLE habit_completions  ENABLE ROW LEVEL SECURITY;
ALTER TABLE water_tracking     ENABLE ROW LEVEL SECURITY;

-- Хелпер: определяет workspace_id по заголовку x-workspace-token
-- Клиент отправляет токен как глобальный HTTP-заголовок.
CREATE OR REPLACE FUNCTION current_workspace_id()
RETURNS UUID
LANGUAGE SQL STABLE SECURITY DEFINER
AS $$
  SELECT id
  FROM   workspaces
  WHERE  access_token = COALESCE(
           current_setting('request.headers', true)::json->>'x-workspace-token',
           ''
         )
  LIMIT 1;
$$;

-- Workspaces: создание открыто для всех; читать только своё
CREATE POLICY "ws_insert"     ON workspaces FOR INSERT WITH CHECK (true);
CREATE POLICY "ws_select_own" ON workspaces FOR SELECT USING (id = current_workspace_id());

-- Остальные таблицы: доступ только через токен
CREATE POLICY "tasks_all"       ON tasks             FOR ALL USING (workspace_id = current_workspace_id());
CREATE POLICY "habits_all"      ON habits            FOR ALL USING (workspace_id = current_workspace_id());
CREATE POLICY "completions_all" ON habit_completions FOR ALL USING (workspace_id = current_workspace_id());
CREATE POLICY "water_all"       ON water_tracking    FOR ALL USING (workspace_id = current_workspace_id());

-- ─── Опциональные индексы для скорости ───────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_tasks_workspace     ON tasks(workspace_id);
CREATE INDEX IF NOT EXISTS idx_habits_workspace    ON habits(workspace_id);
CREATE INDEX IF NOT EXISTS idx_hc_workspace        ON habit_completions(workspace_id);
CREATE INDEX IF NOT EXISTS idx_water_workspace     ON water_tracking(workspace_id);
