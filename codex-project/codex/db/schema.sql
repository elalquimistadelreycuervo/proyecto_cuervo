-- ══════════════════════════════════════════════════════════════════
--  CODEX — Esquema PostgreSQL / Supabase
--  Versión: 1.0  |  Fecha: 2026-04
--  Motor: PostgreSQL 15+  (compatible con Supabase)
-- ══════════════════════════════════════════════════════════════════

-- Extensiones necesarias
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ──────────────────────────────────────────────────────────────────
-- TIPOS ENUMERADOS
-- ──────────────────────────────────────────────────────────────────

CREATE TYPE user_role     AS ENUM ('author', 'admin', 'superadmin');
CREATE TYPE user_status   AS ENUM ('active', 'suspended', 'banned');
CREATE TYPE plan_type     AS ENUM ('free', 'pro', 'editorial');

CREATE TYPE book_status   AS ENUM ('draft', 'processing', 'published', 'archived');
CREATE TYPE book_genre    AS ENUM (
  'novel', 'poetry', 'essay', 'short_story',
  'illustrated', 'manual', 'biography', 'other'
);
CREATE TYPE page_format   AS ENUM ('a4', 'carta', 'a5', 'bolsillo', 'legal', 'cuadrado');
CREATE TYPE cover_style   AS ENUM ('clasica', 'minimalista', 'editorial', 'ilustrado');

CREATE TYPE license_type  AS ENUM (
  'all_rights', 'cc_by', 'cc_by_nc',
  'cc_by_sa', 'cc_by_nc_sa', 'public_domain'
);
CREATE TYPE cert_status   AS ENUM ('active', 'pending_review', 'revoked', 'disputed');

CREATE TYPE payment_status AS ENUM ('paid', 'pending', 'failed', 'refunded');
CREATE TYPE payment_method AS ENUM ('card', 'paypal', 'oxxo', 'transfer', 'crypto');
CREATE TYPE sub_status     AS ENUM ('active', 'cancelled', 'past_due', 'trialing');

CREATE TYPE ai_action      AS ENUM (
  'improve', 'expand', 'rewrite',
  'formal', 'summarize', 'custom'
);
CREATE TYPE event_type     AS ENUM (
  'user_register', 'user_login', 'user_logout',
  'user_suspended', 'user_banned', 'user_deleted',
  'book_created', 'book_published', 'book_deleted',
  'cert_issued', 'cert_revoked',
  'payment_received', 'refund_issued',
  'ai_used', 'admin_action', 'system'
);

-- ──────────────────────────────────────────────────────────────────
-- 1. USUARIOS
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE users (
  id              UUID          PRIMARY KEY DEFAULT uuid_generate_v4(),
  email           TEXT          NOT NULL UNIQUE,
  password_hash   TEXT,                        -- NULL si usa OAuth
  full_name       TEXT          NOT NULL,
  pen_name        TEXT,                        -- Seudónimo opcional
  avatar_url      TEXT,
  bio             TEXT,
  country         TEXT,
  role            user_role     NOT NULL DEFAULT 'author',
  status          user_status   NOT NULL DEFAULT 'active',
  plan            plan_type     NOT NULL DEFAULT 'free',
  email_verified  BOOLEAN       NOT NULL DEFAULT FALSE,
  two_fa_enabled  BOOLEAN       NOT NULL DEFAULT FALSE,
  two_fa_secret   TEXT,
  last_login_at   TIMESTAMPTZ,
  suspended_at    TIMESTAMPTZ,
  suspended_reason TEXT,
  banned_at       TIMESTAMPTZ,
  banned_reason   TEXT,
  admin_note      TEXT,                        -- Nota interna del admin
  created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- OAuth providers
CREATE TABLE oauth_accounts (
  id          UUID  PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  provider    TEXT  NOT NULL,                  -- 'google' | 'facebook' | 'apple'
  provider_id TEXT  NOT NULL,
  email       TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (provider, provider_id)
);

-- Sesiones activas
CREATE TABLE sessions (
  id          UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash  TEXT        NOT NULL UNIQUE,
  device      TEXT,
  ip_address  INET,
  user_agent  TEXT,
  expires_at  TIMESTAMPTZ NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Tokens de recuperación / verificación
CREATE TABLE auth_tokens (
  id          UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type        TEXT        NOT NULL,            -- 'email_verify' | 'password_reset' | '2fa'
  token_hash  TEXT        NOT NULL UNIQUE,
  used        BOOLEAN     NOT NULL DEFAULT FALSE,
  expires_at  TIMESTAMPTZ NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ──────────────────────────────────────────────────────────────────
-- 2. SUSCRIPCIONES Y PAGOS
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE subscriptions (
  id                UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id           UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  plan              plan_type   NOT NULL,
  status            sub_status  NOT NULL DEFAULT 'active',
  price_mxn         NUMERIC(10,2) NOT NULL DEFAULT 0,
  billing_cycle     TEXT        NOT NULL DEFAULT 'monthly', -- 'monthly' | 'yearly'
  current_period_start TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  current_period_end   TIMESTAMPTZ NOT NULL,
  cancel_at_period_end BOOLEAN   NOT NULL DEFAULT FALSE,
  cancelled_at      TIMESTAMPTZ,
  trial_end         TIMESTAMPTZ,
  stripe_sub_id     TEXT,                      -- ID externo (Stripe / provider)
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE payments (
  id              UUID           PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id         UUID           NOT NULL REFERENCES users(id) ON DELETE SET NULL,
  subscription_id UUID           REFERENCES subscriptions(id) ON DELETE SET NULL,
  amount_mxn      NUMERIC(10,2)  NOT NULL,
  currency        TEXT           NOT NULL DEFAULT 'MXN',
  method          payment_method NOT NULL,
  status          payment_status NOT NULL DEFAULT 'pending',
  description     TEXT,
  stripe_pi_id    TEXT,                        -- Payment Intent ID externo
  receipt_url     TEXT,
  refunded_at     TIMESTAMPTZ,
  refund_reason   TEXT,
  refund_amount   NUMERIC(10,2),
  admin_note      TEXT,
  metadata        JSONB          DEFAULT '{}',
  created_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- ──────────────────────────────────────────────────────────────────
-- 3. LIBROS
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE books (
  id              UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id         UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title           TEXT        NOT NULL,
  subtitle        TEXT,
  synopsis        TEXT,
  dedication      TEXT,
  keywords        TEXT[],                      -- Array de palabras clave
  genre           book_genre  NOT NULL DEFAULT 'other',
  status          book_status NOT NULL DEFAULT 'draft',
  page_format     page_format NOT NULL DEFAULT 'carta',
  cover_style     cover_style NOT NULL DEFAULT 'clasica',
  body_font       TEXT        NOT NULL DEFAULT 'Garamond',
  title_font      TEXT        NOT NULL DEFAULT 'Playfair Display',
  font_size_pt    SMALLINT    NOT NULL DEFAULT 11,
  line_height     NUMERIC(3,1) NOT NULL DEFAULT 1.8,
  accent_color    TEXT        NOT NULL DEFAULT '#b8860b',
  edition         TEXT        NOT NULL DEFAULT '1ª Edición',
  pub_year        SMALLINT    NOT NULL DEFAULT 2026,
  language        TEXT        NOT NULL DEFAULT 'es',
  page_count      INTEGER,                     -- Calculado al generar PDF
  word_count      INTEGER,                     -- Calculado al guardar
  download_count  INTEGER     NOT NULL DEFAULT 0,
  pdf_url         TEXT,                        -- URL del PDF final en Storage
  cover_url       TEXT,                        -- URL de imagen de portada
  published_at    TIMESTAMPTZ,
  archived_at     TIMESTAMPTZ,
  metadata        JSONB       DEFAULT '{}',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Secciones / capítulos de cada libro
CREATE TABLE book_sections (
  id          UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  book_id     UUID        NOT NULL REFERENCES books(id) ON DELETE CASCADE,
  position    SMALLINT    NOT NULL DEFAULT 0,  -- Orden de aparición
  type        TEXT        NOT NULL DEFAULT 'chapter', -- 'cover'|'legal'|'toc'|'intro'|'chapter'|'bibliography'
  title       TEXT        NOT NULL DEFAULT '',
  content     TEXT        NOT NULL DEFAULT '',
  word_count  INTEGER     NOT NULL DEFAULT 0,
  ai_improved BOOLEAN     NOT NULL DEFAULT FALSE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (book_id, position)
);

-- Archivos adjuntos (imágenes, manuscritos subidos)
CREATE TABLE book_files (
  id          UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  book_id     UUID        NOT NULL REFERENCES books(id) ON DELETE CASCADE,
  section_id  UUID        REFERENCES book_sections(id) ON DELETE SET NULL,
  name        TEXT        NOT NULL,
  file_type   TEXT        NOT NULL,            -- 'manuscript'|'image'|'cover'
  mime_type   TEXT        NOT NULL,
  size_bytes  BIGINT      NOT NULL DEFAULT 0,
  storage_path TEXT       NOT NULL,            -- Path en Supabase Storage
  url         TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ──────────────────────────────────────────────────────────────────
-- 4. DERECHOS DE AUTOR Y CERTIFICADOS
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE copyright_registrations (
  id              UUID         PRIMARY KEY DEFAULT uuid_generate_v4(),
  book_id         UUID         NOT NULL UNIQUE REFERENCES books(id) ON DELETE CASCADE,
  user_id         UUID         NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reg_code        TEXT         NOT NULL UNIQUE, -- CDX-2026-XXXXXX
  license         license_type NOT NULL DEFAULT 'all_rights',
  isbn            TEXT,
  deposito_legal  TEXT,
  sha256_hash     TEXT         NOT NULL,        -- Hash del contenido del libro
  fingerprint     TEXT         NOT NULL,        -- Marca de agua invisible
  cert_pdf_url    TEXT,                         -- URL del certificado PDF
  status          cert_status  NOT NULL DEFAULT 'active',
  revoked_at      TIMESTAMPTZ,
  revoke_reason   TEXT,
  oath_signed      BOOLEAN      NOT NULL DEFAULT FALSE,
  oath_timestamp   TIMESTAMPTZ,
  oath_ip          INET,
  plag_result      TEXT         NOT NULL DEFAULT 'clean',  -- 'clean'|'warning'|'blocked'
  issued_at        TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Disputas de derechos
CREATE TABLE copyright_disputes (
  id              UUID  PRIMARY KEY DEFAULT uuid_generate_v4(),
  reg_id          UUID  NOT NULL REFERENCES copyright_registrations(id) ON DELETE CASCADE,
  claimant_name   TEXT  NOT NULL,
  claimant_email  TEXT  NOT NULL,
  description     TEXT  NOT NULL,
  evidence_url    TEXT,
  status          TEXT  NOT NULL DEFAULT 'open', -- 'open'|'reviewing'|'resolved'|'dismissed'
  resolution      TEXT,
  resolved_by     UUID  REFERENCES users(id) ON DELETE SET NULL,
  resolved_at     TIMESTAMPTZ,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ──────────────────────────────────────────────────────────────────
-- 5. IA — USO Y HISTORIAL
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE ai_usage (
  id              UUID      PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id         UUID      NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  book_id         UUID      REFERENCES books(id) ON DELETE SET NULL,
  section_id      UUID      REFERENCES book_sections(id) ON DELETE SET NULL,
  action          ai_action NOT NULL,
  prompt_tokens   INTEGER   NOT NULL DEFAULT 0,
  completion_tokens INTEGER NOT NULL DEFAULT 0,
  total_tokens    INTEGER   NOT NULL DEFAULT 0,
  model           TEXT      NOT NULL DEFAULT 'claude-sonnet-4-20250514',
  instruction     TEXT,                        -- Instrucción libre si action='custom'
  success         BOOLEAN   NOT NULL DEFAULT TRUE,
  error_msg       TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Cuota diaria de tokens por usuario
CREATE TABLE ai_quotas (
  id              UUID  PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id         UUID  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  date            DATE  NOT NULL DEFAULT CURRENT_DATE,
  tokens_used     INTEGER NOT NULL DEFAULT 0,
  limit_tokens    INTEGER NOT NULL DEFAULT 5000,  -- Límite según plan
  UNIQUE (user_id, date)
);

-- ──────────────────────────────────────────────────────────────────
-- 6. NOTIFICACIONES
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE notifications (
  id          UUID    PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID    NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type        TEXT    NOT NULL,  -- 'book_ready'|'cert_issued'|'payment'|'system'|'dispute'
  title       TEXT    NOT NULL,
  body        TEXT    NOT NULL,
  action_url  TEXT,
  read        BOOLEAN NOT NULL DEFAULT FALSE,
  read_at     TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Preferencias de notificación
CREATE TABLE notification_prefs (
  user_id           UUID    PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  book_ready        BOOLEAN NOT NULL DEFAULT TRUE,
  cert_issued       BOOLEAN NOT NULL DEFAULT TRUE,
  payment_received  BOOLEAN NOT NULL DEFAULT TRUE,
  platform_news     BOOLEAN NOT NULL DEFAULT FALSE,
  monthly_summary   BOOLEAN NOT NULL DEFAULT TRUE,
  login_alerts      BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ──────────────────────────────────────────────────────────────────
-- 7. LOG DE ACTIVIDAD / AUDITORÍA
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE activity_log (
  id          BIGSERIAL   PRIMARY KEY,
  event       event_type  NOT NULL,
  user_id     UUID        REFERENCES users(id) ON DELETE SET NULL,
  target_id   UUID,                            -- ID del recurso afectado
  target_type TEXT,                            -- 'user'|'book'|'payment'|'cert'
  actor_id    UUID        REFERENCES users(id) ON DELETE SET NULL, -- Admin que ejecutó
  description TEXT        NOT NULL,
  ip_address  INET,
  user_agent  TEXT,
  metadata    JSONB       DEFAULT '{}',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ──────────────────────────────────────────────────────────────────
-- 8. CONFIGURACIÓN DEL SISTEMA (admin)
-- ──────────────────────────────────────────────────────────────────

CREATE TABLE system_config (
  key         TEXT  PRIMARY KEY,
  value       JSONB NOT NULL,
  description TEXT,
  updated_by  UUID  REFERENCES users(id) ON DELETE SET NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Valores por defecto
INSERT INTO system_config (key, value, description) VALUES
  ('maintenance_mode',    'false',                       'Modo mantenimiento activo'),
  ('registration_open',   'true',                        'Permite nuevos registros'),
  ('ai_enabled',          'true',                        'IA habilitada en la plataforma'),
  ('ai_daily_limit_free', '5000',                        'Tokens IA/día plan gratuito'),
  ('ai_daily_limit_pro',  '50000',                       'Tokens IA/día plan Pro'),
  ('free_book_limit',     '3',                           'Libros máximos plan gratuito'),
  ('free_storage_gb',     '1',                           'Almacenamiento GB plan gratuito'),
  ('watermark_default',   'true',                        'Marca de agua por defecto'),
  ('auto_cert',           'true',                        'Certificados automáticos al publicar'),
  ('plans_pricing',       '{"pro":990,"editorial":2990}','Precios en MXN por plan');

-- ──────────────────────────────────────────────────────────────────
-- ÍNDICES — Optimización de consultas frecuentes
-- ──────────────────────────────────────────────────────────────────

-- Usuarios
CREATE INDEX idx_users_email        ON users(email);
CREATE INDEX idx_users_role         ON users(role);
CREATE INDEX idx_users_status       ON users(status);
CREATE INDEX idx_users_plan         ON users(plan);
CREATE INDEX idx_users_created_at   ON users(created_at DESC);

-- Sesiones y tokens
CREATE INDEX idx_sessions_user      ON sessions(user_id);
CREATE INDEX idx_sessions_expires   ON sessions(expires_at);
CREATE INDEX idx_auth_tokens_user   ON auth_tokens(user_id);
CREATE INDEX idx_auth_tokens_type   ON auth_tokens(type);

-- Libros
CREATE INDEX idx_books_user         ON books(user_id);
CREATE INDEX idx_books_status       ON books(status);
CREATE INDEX idx_books_genre        ON books(genre);
CREATE INDEX idx_books_created_at   ON books(created_at DESC);
CREATE INDEX idx_books_published_at ON books(published_at DESC);

-- Secciones
CREATE INDEX idx_sections_book      ON book_sections(book_id, position);

-- Copyright
CREATE INDEX idx_copyright_user     ON copyright_registrations(user_id);
CREATE INDEX idx_copyright_reg_code ON copyright_registrations(reg_code);
CREATE INDEX idx_copyright_status   ON copyright_registrations(status);
CREATE INDEX idx_copyright_pending  ON copyright_registrations(status) WHERE status = 'pending_review';

-- Pagos
CREATE INDEX idx_payments_user      ON payments(user_id);
CREATE INDEX idx_payments_status    ON payments(status);
CREATE INDEX idx_payments_created   ON payments(created_at DESC);

-- Subscripciones
CREATE INDEX idx_subs_user          ON subscriptions(user_id);
CREATE INDEX idx_subs_status        ON subscriptions(status);

-- IA
CREATE INDEX idx_ai_usage_user      ON ai_usage(user_id);
CREATE INDEX idx_ai_usage_date      ON ai_usage(created_at DESC);
CREATE INDEX idx_ai_quotas_user_date ON ai_quotas(user_id, date);

-- Notificaciones
CREATE INDEX idx_notifs_user        ON notifications(user_id);
CREATE INDEX idx_notifs_read        ON notifications(user_id, read);
CREATE INDEX idx_notifs_created     ON notifications(created_at DESC);

-- Log
CREATE INDEX idx_log_event          ON activity_log(event);
CREATE INDEX idx_log_user           ON activity_log(user_id);
CREATE INDEX idx_log_created        ON activity_log(created_at DESC);

-- ──────────────────────────────────────────────────────────────────
-- TRIGGERS — updated_at automático
-- ──────────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_users_updated           BEFORE UPDATE ON users                    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_books_updated           BEFORE UPDATE ON books                    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_sections_updated        BEFORE UPDATE ON book_sections             FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_payments_updated        BEFORE UPDATE ON payments                  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_subscriptions_updated   BEFORE UPDATE ON subscriptions             FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_copyright_updated       BEFORE UPDATE ON copyright_registrations   FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_disputes_updated        BEFORE UPDATE ON copyright_disputes        FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Trigger: log automático cuando se publica un libro
CREATE OR REPLACE FUNCTION log_book_published()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.status = 'published' AND OLD.status != 'published' THEN
    INSERT INTO activity_log (event, user_id, target_id, target_type, description)
    VALUES ('book_published', NEW.user_id, NEW.id, 'book', 'Libro publicado: ' || NEW.title);
    UPDATE books SET published_at = NOW() WHERE id = NEW.id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_book_published
  AFTER UPDATE ON books
  FOR EACH ROW EXECUTE FUNCTION log_book_published();

-- Trigger: auto-crear cuota IA al registrarse
CREATE OR REPLACE FUNCTION create_user_defaults()
RETURNS TRIGGER AS $$
BEGIN
  -- Preferencias de notificación
  INSERT INTO notification_prefs (user_id) VALUES (NEW.id);
  -- Log de registro
  INSERT INTO activity_log (event, user_id, target_id, target_type, description)
  VALUES ('user_register', NEW.id, NEW.id, 'user', 'Nuevo usuario registrado: ' || NEW.email);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_defaults
  AFTER INSERT ON users
  FOR EACH ROW EXECUTE FUNCTION create_user_defaults();

-- ──────────────────────────────────────────────────────────────────
-- ROW LEVEL SECURITY (RLS) — Supabase
-- ──────────────────────────────────────────────────────────────────

ALTER TABLE users                    ENABLE ROW LEVEL SECURITY;
ALTER TABLE books                    ENABLE ROW LEVEL SECURITY;
ALTER TABLE book_sections            ENABLE ROW LEVEL SECURITY;
ALTER TABLE book_files               ENABLE ROW LEVEL SECURITY;
ALTER TABLE copyright_registrations  ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscriptions            ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications            ENABLE ROW LEVEL SECURITY;
ALTER TABLE ai_usage                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE ai_quotas                ENABLE ROW LEVEL SECURITY;

-- Política: cada usuario ve solo sus propios datos
CREATE POLICY "users_self"       ON users                   FOR ALL USING (auth.uid() = id);
CREATE POLICY "books_owner"      ON books                   FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "sections_owner"   ON book_sections           FOR ALL USING (auth.uid() = (SELECT user_id FROM books WHERE id = book_id));
CREATE POLICY "files_owner"      ON book_files              FOR ALL USING (auth.uid() = (SELECT user_id FROM books WHERE id = book_id));
CREATE POLICY "copyright_owner"  ON copyright_registrations FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "payments_owner"   ON payments                FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "subs_owner"       ON subscriptions           FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "notifs_owner"     ON notifications           FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "ai_usage_owner"   ON ai_usage                FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "ai_quotas_owner"  ON ai_quotas               FOR ALL USING (auth.uid() = user_id);

-- Política: admins ven todo (rol en JWT)
CREATE POLICY "admin_all_users"    ON users                   FOR ALL USING ((auth.jwt() ->> 'role') IN ('admin','superadmin'));
CREATE POLICY "admin_all_books"    ON books                   FOR ALL USING ((auth.jwt() ->> 'role') IN ('admin','superadmin'));
CREATE POLICY "admin_all_payments" ON payments                FOR ALL USING ((auth.jwt() ->> 'role') IN ('admin','superadmin'));
CREATE POLICY "admin_all_subs"     ON subscriptions           FOR ALL USING ((auth.jwt() ->> 'role') IN ('admin','superadmin'));
CREATE POLICY "admin_all_certs"    ON copyright_registrations FOR ALL USING ((auth.jwt() ->> 'role') IN ('admin','superadmin'));

-- ──────────────────────────────────────────────────────────────────
-- VISTAS ÚTILES
-- ──────────────────────────────────────────────────────────────────

-- Vista: resumen de usuario con estadísticas
CREATE VIEW v_user_summary AS
SELECT
  u.id, u.email, u.full_name, u.pen_name, u.role, u.status, u.plan,
  u.country, u.created_at, u.last_login_at,
  COUNT(DISTINCT b.id)   AS total_books,
  COUNT(DISTINCT b.id) FILTER (WHERE b.status = 'published') AS published_books,
  COUNT(DISTINCT cr.id)  AS certificates,
  COALESCE(SUM(p.amount_mxn) FILTER (WHERE p.status = 'paid'), 0) AS total_paid_mxn
FROM users u
LEFT JOIN books b   ON b.user_id = u.id
LEFT JOIN copyright_registrations cr ON cr.user_id = u.id
LEFT JOIN payments p ON p.user_id = u.id
GROUP BY u.id;

-- Vista: dashboard de KPIs para admin
CREATE VIEW v_platform_kpis AS
SELECT
  (SELECT COUNT(*) FROM users WHERE status = 'active')         AS active_users,
  (SELECT COUNT(*) FROM users WHERE DATE(created_at) = CURRENT_DATE) AS new_users_today,
  (SELECT COUNT(*) FROM books WHERE status = 'published')       AS published_books,
  (SELECT COUNT(*) FROM copyright_registrations WHERE status = 'active') AS active_certs,
  (SELECT COALESCE(SUM(amount_mxn),0) FROM payments WHERE status='paid'
   AND DATE_TRUNC('month', created_at) = DATE_TRUNC('month', NOW())) AS revenue_this_month,
  (SELECT COUNT(*) FROM payments WHERE status = 'pending')       AS pending_payments,
  (SELECT COALESCE(SUM(total_tokens),0) FROM ai_usage
   WHERE DATE(created_at) = CURRENT_DATE)                       AS ai_tokens_today;

-- Vista: libros con info del autor y certificado
CREATE VIEW v_book_full AS
SELECT
  b.*,
  u.full_name AS author_name, u.email AS author_email, u.plan AS author_plan,
  cr.reg_code, cr.license, cr.status AS cert_status, cr.sha256_hash
FROM books b
JOIN users u ON u.id = b.user_id
LEFT JOIN copyright_registrations cr ON cr.book_id = b.id;

-- ══════════════════════════════════════════════════════════════════
--  FIN DEL ESQUEMA
-- ══════════════════════════════════════════════════════════════════
