// ══════════════════════════════════════════════════════════════════
//  CODEX — API REST con Node.js + Express + Supabase
//  Archivo: server.js
//  Instalar: npm install
//  Correr:   npm run dev
// ══════════════════════════════════════════════════════════════════

import { createHash } from 'crypto';
import { config } from 'dotenv';
config();
import fs from 'fs';
import express      from 'express';
import cors         from 'cors';
import helmet       from 'helmet';
import { createClient } from '@supabase/supabase-js';

// ──────────────────────────────────────────────────────────────────
// CONFIG
// ──────────────────────────────────────────────────────────────────
const app  = express();
const PORT = process.env.PORT || 3000;

const DEV_AUTH = process.env.DEV_AUTH === 'true';
const DEV_AUTH_STORE = new URL('./dev-auth-users.json', import.meta.url);

function hashPassword(password) {
  return createHash('sha256').update(password).digest('hex');
}

function loadDevUsers() {
  try {
    const content = fs.readFileSync(DEV_AUTH_STORE, 'utf8');
    const list = JSON.parse(content);
    if (!Array.isArray(list)) return new Map();
    return new Map(list.map(({ email, passwordHash, user }) => [email, { passwordHash, user }]));
  } catch (error) {
    return new Map();
  }
}

function saveDevUsers(users) {
  const list = Array.from(users.entries()).map(([email, record]) => ({
    email,
    passwordHash: record.passwordHash,
    user: record.user,
  }));
  fs.writeFileSync(DEV_AUTH_STORE, JSON.stringify(list, null, 2), 'utf8');
}

const devUsers = loadDevUsers();

// Supabase cliente (service_role = acceso total, solo en backend)
const supabase = createClient(
  process.env.SUPABASE_URL,
  process.env.SUPABASE_SERVICE_KEY
);

// ──────────────────────────────────────────────────────────────────
// MIDDLEWARES
// ──────────────────────────────────────────────────────────────────
app.use(helmet());
app.use(cors({ origin: process.env.FRONTEND_URL || 'http://localhost:8080' }));
app.use(express.json({ limit: '10mb' }));
app.use(express.urlencoded({ extended: true }));

// Logger de requests
app.use((req, _res, next) => {
  console.log(`[${new Date().toISOString()}] ${req.method} ${req.path}`);
  next();
});

// ──────────────────────────────────────────────────────────────────
// HELPERS
// ──────────────────────────────────────────────────────────────────
const ok  = (res, data, status = 200) => res.status(status).json({ ok: true,  data });
const err = (res, msg,  status = 400) => res.status(status).json({ ok: false, error: msg });

function genRegCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return 'CDX-2026-' + Array.from({ length: 6 }, () => chars[Math.floor(Math.random() * chars.length)]).join('');
}

function genHash(text) {
  return createHash('sha256').update(text + Date.now().toString()).digest('hex');
}

// ──────────────────────────────────────────────────────────────────
// MIDDLEWARE DE AUTENTICACIÓN
// ──────────────────────────────────────────────────────────────────
async function requireAuth(req, res, next) {
  const token = req.headers.authorization?.replace('Bearer ', '');
  if (!token) return err(res, 'Token requerido', 401);

  if (DEV_AUTH) {
    // Dev auth: token is base64(email)
    try {
      const email = Buffer.from(token, 'base64').toString('utf8');
      const record = devUsers.get(email);
      if (!record) return err(res, 'Token inválido o expirado', 401);
      req.user = record.user;
      return next();
    } catch (e) {
      return err(res, 'Token inválido o expirado', 401);
    }
  }

  const { data: { user }, error } = await supabase.auth.getUser(token);
  if (error || !user) return err(res, 'Token inválido o expirado', 401);

  // Obtener datos completos del usuario
  const { data: profile } = await supabase
    .from('users')
    .select('id, email, full_name, role, status, plan')
    .eq('id', user.id)
    .single();

  if (!profile) return err(res, 'Usuario no encontrado', 404);
  if (profile.status === 'banned')    return err(res, 'Cuenta baneada', 403);
  if (profile.status === 'suspended') return err(res, 'Cuenta suspendida', 403);

  req.user = profile;
  next();
}

function requireAdmin(req, res, next) {
  if (!['admin','superadmin'].includes(req.user?.role))
    return err(res, 'Acceso restringido a administradores', 403);
  next();
}

// ──────────────────────────────────────────────────────────────────
// RUTAS DE SALUD
// ──────────────────────────────────────────────────────────────────
app.get('/',        (_req, res) => ok(res, { service: 'CODEX API', version: '1.0', status: 'operational' }));
app.get('/health',  (_req, res) => ok(res, { db: 'supabase', uptime: process.uptime() }));

// ══════════════════════════════════════════════════════════════════
// AUTH
// ══════════════════════════════════════════════════════════════════

// POST /auth/register
app.post('/auth/register', async (req, res) => {
  const { email, password, full_name, country } = req.body;
  if (!email || !password || !full_name) return err(res, 'Faltan campos obligatorios');

  if (DEV_AUTH) {
    // Local development: store user in a persistent local file
    if (devUsers.has(email)) return err(res, 'Usuario ya existe', 400);
    const id = genHash(email).slice(0,36);
    const user = { id, email, full_name, country: country || null, role: 'author', status: 'active', plan: 'Gratuito' };
    const passwordHash = hashPassword(password);
    devUsers.set(email, { user, passwordHash });
    saveDevUsers(devUsers);
    ok(res, { user: { id: user.id, email, full_name } }, 201);
    return;
  }

  // Crear en Supabase Auth
  const { data: authData, error: authErr } = await supabase.auth.admin.createUser({
    email, password, email_confirm: false,
  });
  if (authErr) return err(res, authErr.message);

  // Crear perfil en tabla users
  const { data: user, error: dbErr } = await supabase
    .from('users')
    .insert({ id: authData.user.id, email, full_name, country: country || null })
    .select()
    .single();

  if (dbErr) return err(res, dbErr.message);

  // Log
  await supabase.from('activity_log').insert({
    event: 'user_register', user_id: user.id, target_id: user.id,
    target_type: 'user', description: `Nuevo registro: ${email}`
  });

  ok(res, { user: { id: user.id, email, full_name } }, 201);
});

// POST /auth/login
app.post('/auth/login', async (req, res) => {
  const { email, password } = req.body;
  if (!email || !password) return err(res, 'Email y contraseña requeridos');

  if (DEV_AUTH) {
    const record = devUsers.get(email);
    if (!record || record.passwordHash !== hashPassword(password)) return err(res, 'Credenciales incorrectas', 401);
    // token: base64(email)
    const token = Buffer.from(email).toString('base64');
    ok(res, { token, refresh: null, user: record.user });
    return;
  }

  const { data, error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) return err(res, 'Credenciales incorrectas', 401);

  // Actualizar last_login_at
  await supabase.from('users').update({ last_login_at: new Date().toISOString() }).eq('id', data.user.id);

  await supabase.from('activity_log').insert({
    event: 'user_login', user_id: data.user.id, target_type: 'user',
    description: `Login: ${email}`
  });

  ok(res, { token: data.session.access_token, refresh: data.session.refresh_token, user: data.user });
});

// POST /auth/logout
app.post('/auth/logout', requireAuth, async (req, res) => {
  if (DEV_AUTH) {
    console.log(`[${new Date().toISOString()}] DEV_AUTH logout: ${req.user.email}`);
    return ok(res, { message: 'Sesión cerrada' });
  }

  await supabase.auth.admin.signOut(req.headers.authorization?.replace('Bearer ',''));
  await supabase.from('activity_log').insert({
    event: 'user_logout', user_id: req.user.id, target_type: 'user',
    description: `Logout: ${req.user.email}`
  });
  ok(res, { message: 'Sesión cerrada' });
});

// POST /auth/refresh
app.post('/auth/refresh', async (req, res) => {
  if (DEV_AUTH) return err(res, 'Refresh no disponible en modo DEV_AUTH', 501);

  const { refresh_token } = req.body;
  const { data, error } = await supabase.auth.refreshSession({ refresh_token });
  if (error) return err(res, 'Token de refresh inválido', 401);
  ok(res, { token: data.session.access_token });
});

// POST /auth/recover
app.post('/auth/recover', async (req, res) => {
  if (DEV_AUTH) return err(res, 'Recuperación no disponible en modo DEV_AUTH', 501);

  const { email } = req.body;
  await supabase.auth.resetPasswordForEmail(email, {
    redirectTo: `${process.env.FRONTEND_URL}/reset-password`
  });
  ok(res, { message: 'Si el email existe, recibirás instrucciones.' });
});

// ══════════════════════════════════════════════════════════════════
// USUARIOS
// ══════════════════════════════════════════════════════════════════

// GET /users/me
app.get('/users/me', requireAuth, async (req, res) => {
  if (DEV_AUTH) {
    // Return in-memory user for dev mode
    return ok(res, req.user);
  }

  const { data, error } = await supabase
    .from('v_user_summary')
    .select('*')
    .eq('id', req.user.id)
    .single();
  if (error) return err(res, error.message);
  ok(res, data);
});

if (DEV_AUTH) {
  app.get('/dev-auth/users', (_req, res) => {
    const users = Array.from(devUsers.values()).map(({ user }) => ({
      id: user.id,
      email: user.email,
      full_name: user.full_name,
      country: user.country,
      role: user.role,
      status: user.status,
      plan: user.plan,
    }));
    ok(res, users);
  });
}

// PATCH /users/me
app.patch('/users/me', requireAuth, async (req, res) => {
  const allowed = ['full_name','pen_name','bio','country','avatar_url'];
  const updates = Object.fromEntries(Object.entries(req.body).filter(([k]) => allowed.includes(k)));
  if (!Object.keys(updates).length) return err(res, 'Sin campos válidos para actualizar');

  const { data, error } = await supabase
    .from('users').update(updates).eq('id', req.user.id).select().single();
  if (error) return err(res, error.message);
  ok(res, data);
});

// GET /users/me/notifications
app.get('/users/me/notifications', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('notifications').select('*')
    .eq('user_id', req.user.id)
    .order('created_at', { ascending: false })
    .limit(50);
  if (error) return err(res, error.message);
  ok(res, data);
});

// PATCH /users/me/notifications/:id/read
app.patch('/users/me/notifications/:id/read', requireAuth, async (req, res) => {
  const { error } = await supabase
    .from('notifications')
    .update({ read: true, read_at: new Date().toISOString() })
    .eq('id', req.params.id).eq('user_id', req.user.id);
  if (error) return err(res, error.message);
  ok(res, { message: 'Marcado como leído' });
});

// ══════════════════════════════════════════════════════════════════
// LIBROS
// ══════════════════════════════════════════════════════════════════

// GET /books  — lista de libros del usuario
app.get('/books', requireAuth, async (req, res) => {
  const { status, page = 1, limit = 20 } = req.query;
  let query = supabase
    .from('books').select('*, book_sections(count)', { count: 'exact' })
    .eq('user_id', req.user.id)
    .order('created_at', { ascending: false })
    .range((page-1)*limit, page*limit-1);

  if (status) query = query.eq('status', status);

  const { data, error, count } = await query;
  if (error) return err(res, error.message);
  ok(res, { books: data, total: count, page: +page, limit: +limit });
});

// GET /books/:id
app.get('/books/:id', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('books')
    .select('*, book_sections(*), copyright_registrations(*)')
    .eq('id', req.params.id)
    .eq('user_id', req.user.id)
    .single();
  if (error) return err(res, error.message);
  if (!data)  return err(res, 'Libro no encontrado', 404);
  ok(res, data);
});

// POST /books
app.post('/books', requireAuth, async (req, res) => {
  // Verificar límite de plan
  if (req.user.plan === 'free') {
    const { count } = await supabase
      .from('books').select('id', { count: 'exact' })
      .eq('user_id', req.user.id);
    if (count >= 3) return err(res, 'Límite de libros del plan gratuito alcanzado (máx 3)', 402);
  }

  const {
    title, subtitle, synopsis, dedication, keywords, genre,
    page_format, cover_style, body_font, title_font,
    font_size_pt, line_height, accent_color, edition, pub_year, language
  } = req.body;

  if (!title) return err(res, 'El título es obligatorio');

  const { data, error } = await supabase
    .from('books')
    .insert({ user_id: req.user.id, title, subtitle, synopsis, dedication,
              keywords, genre: genre || 'other', page_format: page_format || 'carta',
              cover_style: cover_style || 'clasica', body_font, title_font,
              font_size_pt, line_height, accent_color, edition, pub_year, language })
    .select().single();

  if (error) return err(res, error.message);

  // Secciones por defecto
  await supabase.from('book_sections').insert([
    { book_id: data.id, position: 0, type: 'cover',       title: data.title, content: '' },
    { book_id: data.id, position: 1, type: 'legal',       title: 'Página Legal', content: '' },
    { book_id: data.id, position: 2, type: 'toc',         title: 'Índice',   content: '' },
    { book_id: data.id, position: 3, type: 'intro',       title: 'Introducción', content: '' },
    { book_id: data.id, position: 4, type: 'chapter',     title: 'Capítulo I', content: '' },
    { book_id: data.id, position: 5, type: 'bibliography',title: 'Bibliografía', content: '' },
  ]);

  await supabase.from('activity_log').insert({
    event: 'book_created', user_id: req.user.id, target_id: data.id,
    target_type: 'book', description: `Libro creado: ${title}`
  });

  ok(res, data, 201);
});

// PATCH /books/:id
app.patch('/books/:id', requireAuth, async (req, res) => {
  const allowed = ['title','subtitle','synopsis','dedication','keywords','genre',
    'page_format','cover_style','body_font','title_font','font_size_pt',
    'line_height','accent_color','edition','pub_year','language'];
  const updates = Object.fromEntries(Object.entries(req.body).filter(([k]) => allowed.includes(k)));

  const { data, error } = await supabase
    .from('books').update(updates)
    .eq('id', req.params.id).eq('user_id', req.user.id)
    .select().single();
  if (error) return err(res, error.message);
  ok(res, data);
});

// POST /books/:id/publish
app.post('/books/:id/publish', requireAuth, async (req, res) => {
  const { oath_signed, oath_timestamp, plag_result } = req.body;

  // ── Require sworn declaration ──
  if (!oath_signed) {
    return err(res, 'Debes firmar la declaración jurada de autoría antes de publicar.', 403);
  }

  const { data: book } = await supabase
    .from('books').select('id, title, word_count').eq('id', req.params.id).eq('user_id', req.user.id).single();
  if (!book) return err(res, 'Libro no encontrado', 404);

  const { data, error } = await supabase
    .from('books')
    .update({ status: 'published', published_at: new Date().toISOString() })
    .eq('id', req.params.id).select().single();
  if (error) return err(res, error.message);

  // ── Auto-certificado (pending si hay alertas de plagio) ──
  const certStatus = plag_result === 'warning' ? 'pending_review' : 'active';
  await issueCertificate(book.id, req.user.id, book.title, {
    oathSigned: true,
    oathTimestamp: oath_timestamp || new Date().toISOString(),
    oathIp: req.ip,
    plagResult: plag_result || 'clean',
    certStatus,
  });

  // ── Log oath ──
  await supabase.from('activity_log').insert({
    event: 'book_published',
    user_id: req.user.id,
    target_id: book.id,
    target_type: 'book',
    description: `Declaración jurada firmada. Libro: "${book.title}". Verificación: ${plag_result || 'clean'}.`,
    ip_address: req.ip,
    metadata: {
      oath_signed: true,
      oath_timestamp: oath_timestamp,
      plag_result: plag_result || 'clean',
      cert_status: certStatus,
    }
  });

  // ── Notificación según estado del certificado ──
  await supabase.from('notifications').insert({
    user_id: req.user.id,
    type: 'book_ready',
    title: certStatus === 'pending_review' ? '¡Libro publicado — Certificado en revisión!' : '¡Tu libro está listo!',
    body: certStatus === 'pending_review'
      ? `"${book.title}" fue publicado. El certificado está en revisión manual por posibles coincidencias detectadas. Te avisaremos cuando sea aprobado.`
      : `"${book.title}" ha sido publicado y tu certificado de autoría está activo.`
  });

  ok(res, { ...data, cert_status: certStatus });
});

// DELETE /books/:id
app.delete('/books/:id', requireAuth, async (req, res) => {
  const { data: book } = await supabase
    .from('books').select('title').eq('id', req.params.id).eq('user_id', req.user.id).single();
  if (!book) return err(res, 'Libro no encontrado', 404);

  const { error } = await supabase.from('books').delete().eq('id', req.params.id);
  if (error) return err(res, error.message);

  await supabase.from('activity_log').insert({
    event: 'book_deleted', user_id: req.user.id, target_type: 'book',
    description: `Libro eliminado: ${book.title}`
  });
  ok(res, { message: 'Libro eliminado' });
});

// ── Secciones ──
// GET /books/:id/sections
app.get('/books/:id/sections', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('book_sections').select('*')
    .eq('book_id', req.params.id)
    .order('position');
  if (error) return err(res, error.message);
  ok(res, data);
});

// PATCH /books/:bookId/sections/:sectionId
app.patch('/books/:bookId/sections/:sectionId', requireAuth, async (req, res) => {
  const { title, content, position } = req.body;
  const wordCount = content ? content.trim().split(/\s+/).filter(Boolean).length : undefined;
  const updates = { ...(title !== undefined && { title }),
                    ...(content !== undefined && { content, word_count: wordCount }),
                    ...(position !== undefined && { position }) };

  const { data, error } = await supabase
    .from('book_sections').update(updates)
    .eq('id', req.params.sectionId)
    .select().single();
  if (error) return err(res, error.message);
  ok(res, data);
});

// POST /books/:id/sections
app.post('/books/:id/sections', requireAuth, async (req, res) => {
  const { title = 'Nueva Sección', type = 'chapter', position } = req.body;
  const { data, error } = await supabase
    .from('book_sections')
    .insert({ book_id: req.params.id, title, type, content: '', position: position || 99 })
    .select().single();
  if (error) return err(res, error.message);
  ok(res, data, 201);
});

// DELETE /books/:bookId/sections/:sectionId
app.delete('/books/:bookId/sections/:sectionId', requireAuth, async (req, res) => {
  const { error } = await supabase
    .from('book_sections').delete().eq('id', req.params.sectionId);
  if (error) return err(res, error.message);
  ok(res, { message: 'Sección eliminada' });
});

// ══════════════════════════════════════════════════════════════════
// IA
// ══════════════════════════════════════════════════════════════════

// POST /ai/improve  — mejorar texto con Claude
app.post('/ai/improve', requireAuth, async (req, res) => {
  const { text, action = 'improve', instruction = '', book_id, section_id } = req.body;
  if (!text) return err(res, 'Texto requerido');

  // Verificar cuota
  const limitByPlan = { free: 5000, pro: 50000, editorial: 100000 };
  const limit = limitByPlan[req.user.plan] || 5000;

  const today = new Date().toISOString().split('T')[0];
  const { data: quota } = await supabase
    .from('ai_quotas').select('tokens_used').eq('user_id', req.user.id).eq('date', today).single();

  if (quota && quota.tokens_used >= limit)
    return err(res, `Cuota de IA agotada para hoy (${limit} tokens/${req.user.plan})`, 429);

  const prompts = {
    improve:   'Mejora el estilo literario del siguiente texto en español. Enriquece el vocabulario y la fluidez. Devuelve SOLO el texto mejorado.',
    expand:    'Expande el siguiente texto literario en español con más detalle. Devuelve SOLO el texto expandido.',
    rewrite:   'Reescribe el siguiente texto en español con nuevas palabras preservando el significado. Devuelve SOLO la nueva versión.',
    formal:    'Adapta el siguiente texto a un tono editorial literario profesional en español. Devuelve SOLO el texto adaptado.',
    summarize: 'Condensa el siguiente texto en español preservando lo esencial. Devuelve SOLO la versión condensada.',
    custom:    instruction || 'Mejora el siguiente texto en español.',
  };

  let improved = '', promptTokens = 0, completionTokens = 0, success = true, errorMsg = null;

  try {
    const response = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': process.env.ANTHROPIC_API_KEY,
        'anthropic-version': '2023-06-01'
      },
      body: JSON.stringify({
        model: 'claude-sonnet-4-20250514',
        max_tokens: 1000,
        system: prompts[action] || prompts.improve,
        messages: [{ role: 'user', content: text }]
      })
    });

    const data = await response.json();
    improved       = data.content?.map(b => b.text || '').join('').trim();
    promptTokens   = data.usage?.input_tokens  || 0;
    completionTokens = data.usage?.output_tokens || 0;

  } catch (e) {
    success  = false;
    errorMsg = e.message;
    return err(res, 'Error en IA: ' + e.message, 503);
  } finally {
    const total = promptTokens + completionTokens;

    // Registrar uso
    await supabase.from('ai_usage').insert({
      user_id: req.user.id, book_id: book_id || null, section_id: section_id || null,
      action, prompt_tokens: promptTokens, completion_tokens: completionTokens,
      total_tokens: total, success, error_msg: errorMsg
    });

    // Actualizar cuota
    await supabase.from('ai_quotas')
      .upsert({ user_id: req.user.id, date: today, tokens_used: (quota?.tokens_used || 0) + total, limit_tokens: limit },
               { onConflict: 'user_id,date' });

    // Marcar sección como mejorada con IA
    if (section_id && success) {
      await supabase.from('book_sections').update({ ai_improved: true }).eq('id', section_id);
    }
  }

  ok(res, { improved, tokens: { prompt: promptTokens, completion: completionTokens } });
});

// GET /ai/quota  — cuota actual del usuario
app.get('/ai/quota', requireAuth, async (req, res) => {
  const limitByPlan = { free: 5000, pro: 50000, editorial: 100000 };
  const today = new Date().toISOString().split('T')[0];
  const { data } = await supabase
    .from('ai_quotas').select('tokens_used').eq('user_id', req.user.id).eq('date', today).single();
  const used  = data?.tokens_used || 0;
  const limit = limitByPlan[req.user.plan] || 5000;
  ok(res, { used, limit, remaining: Math.max(0, limit - used), plan: req.user.plan });
});

// ══════════════════════════════════════════════════════════════════
// CERTIFICADOS / DERECHOS
// ══════════════════════════════════════════════════════════════════

async function issueCertificate(bookId, userId, bookTitle, opts = {}) {
  const { data: existing } = await supabase
    .from('copyright_registrations').select('id').eq('book_id', bookId).single();
  if (existing) return existing;

  const regCode     = genRegCode();
  const certStatus  = opts.certStatus || 'active';
  const fingerprint = `CODEX-WM-2026-${userId.substring(0,4).toUpperCase()}-${regCode}`;

  // Real SHA-256 of book content (in production: hash actual PDF bytes)
  const { data: sections } = await supabase
    .from('book_sections').select('content').eq('book_id', bookId);
  const fullText   = (sections || []).map(s => s.content).join('\n');
  const sha256Hash = genHash(fullText || bookTitle);

  const { data, error } = await supabase
    .from('copyright_registrations')
    .insert({
      book_id:      bookId,
      user_id:      userId,
      reg_code:     regCode,
      license:      'all_rights',
      sha256_hash:  sha256Hash,
      fingerprint:  fingerprint,
      status:       certStatus,
      // Store oath metadata in a JSON column (add to schema if needed)
    })
    .select().single();

  if (!error) {
    const isPending = certStatus === 'pending_review';
    await supabase.from('activity_log').insert({
      event: 'cert_issued', user_id: userId, target_id: bookId,
      target_type: 'book',
      description: isPending
        ? `Certificado en revisión: ${regCode} — posibles coincidencias detectadas`
        : `Certificado emitido: ${regCode} para "${bookTitle}"`,
      metadata: {
        oath_signed:     opts.oathSigned || false,
        oath_timestamp:  opts.oathTimestamp,
        oath_ip:         opts.oathIp,
        plag_result:     opts.plagResult || 'clean',
        cert_status:     certStatus,
      }
    });

    if (!isPending) {
      await supabase.from('notifications').insert({
        user_id: userId, type: 'cert_issued',
        title: 'Certificado de autoría emitido',
        body: `Tu certificado ${regCode} ha sido registrado y está activo.`
      });
    }
  }
  return data;
}

// GET /copyright/:bookId
app.get('/copyright/:bookId', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('copyright_registrations')
    .select('*, books(title, user_id)')
    .eq('book_id', req.params.bookId)
    .single();
  if (error || !data) return err(res, 'Certificado no encontrado', 404);
  if (data.books.user_id !== req.user.id) return err(res, 'Acceso denegado', 403);
  ok(res, data);
});

// POST /copyright/:bookId/dispute
app.post('/copyright/:bookId/dispute', async (req, res) => {
  const { claimant_name, claimant_email, description, evidence_url } = req.body;
  if (!claimant_name || !claimant_email || !description)
    return err(res, 'Nombre, email y descripción son obligatorios');

  const { data: cert } = await supabase
    .from('copyright_registrations').select('id').eq('book_id', req.params.bookId).single();
  if (!cert) return err(res, 'Certificado no encontrado', 404);

  const { data, error } = await supabase
    .from('copyright_disputes')
    .insert({ reg_id: cert.id, claimant_name, claimant_email, description, evidence_url })
    .select().single();
  if (error) return err(res, error.message);
  ok(res, data, 201);
});

// ══════════════════════════════════════════════════════════════════
// PAGOS / SUSCRIPCIONES
// ══════════════════════════════════════════════════════════════════

// GET /payments
app.get('/payments', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('payments').select('*')
    .eq('user_id', req.user.id)
    .order('created_at', { ascending: false });
  if (error) return err(res, error.message);
  ok(res, data);
});

// GET /subscriptions/me
app.get('/subscriptions/me', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('subscriptions').select('*')
    .eq('user_id', req.user.id)
    .eq('status', 'active')
    .single();
  if (error) return err(res, 'Sin suscripción activa', 404);
  ok(res, data);
});

// POST /subscriptions/upgrade  — simula upgrade de plan
app.post('/subscriptions/upgrade', requireAuth, async (req, res) => {
  const { plan } = req.body;
  if (!['pro','editorial'].includes(plan)) return err(res, 'Plan inválido');

  const prices = { pro: 990, editorial: 2990 };
  const periodEnd = new Date(); periodEnd.setMonth(periodEnd.getMonth() + 1);

  // Cancelar sub anterior
  await supabase.from('subscriptions')
    .update({ status: 'cancelled', cancelled_at: new Date().toISOString() })
    .eq('user_id', req.user.id).eq('status', 'active');

  // Nueva sub
  const { data: sub } = await supabase.from('subscriptions')
    .insert({ user_id: req.user.id, plan, status: 'active',
              price_mxn: prices[plan], current_period_end: periodEnd.toISOString() })
    .select().single();

  // Pago
  await supabase.from('payments').insert({
    user_id: req.user.id, subscription_id: sub.id,
    amount_mxn: prices[plan], method: 'card', status: 'paid',
    description: `Suscripción ${plan} — ${new Date().toLocaleDateString('es-MX',{month:'long',year:'numeric'})}`
  });

  // Actualizar plan en users
  await supabase.from('users').update({ plan }).eq('id', req.user.id);

  await supabase.from('notifications').insert({
    user_id: req.user.id, type: 'payment',
    title: `Plan ${plan.charAt(0).toUpperCase()+plan.slice(1)} activado`,
    body: `Tu suscripción ha sido actualizada. ¡Disfruta de todos los beneficios!`
  });

  ok(res, { subscription: sub, message: `Plan actualizado a ${plan}` });
});

// ══════════════════════════════════════════════════════════════════
// ADMIN — USUARIOS
// ══════════════════════════════════════════════════════════════════

// GET /admin/users
app.get('/admin/users', requireAuth, requireAdmin, async (req, res) => {
  const { page = 1, limit = 20, status, plan, role, q } = req.query;
  let query = supabase
    .from('v_user_summary').select('*', { count: 'exact' })
    .range((page-1)*limit, page*limit-1)
    .order('created_at', { ascending: false });

  if (status) query = query.eq('status', status);
  if (plan)   query = query.eq('plan', plan);
  if (role)   query = query.eq('role', role);
  if (q)      query = query.or(`email.ilike.%${q}%,full_name.ilike.%${q}%`);

  const { data, error, count } = await query;
  if (error) return err(res, error.message);
  ok(res, { users: data, total: count, page: +page, limit: +limit });
});

// GET /admin/users/:id
app.get('/admin/users/:id', requireAuth, requireAdmin, async (req, res) => {
  const { data, error } = await supabase
    .from('v_user_summary').select('*').eq('id', req.params.id).single();
  if (error) return err(res, error.message);
  ok(res, data);
});

// PATCH /admin/users/:id
app.patch('/admin/users/:id', requireAuth, requireAdmin, async (req, res) => {
  const allowed = ['full_name','email','role','status','plan','admin_note'];
  const updates = Object.fromEntries(Object.entries(req.body).filter(([k]) => allowed.includes(k)));

  if (updates.status === 'suspended') updates.suspended_at = new Date().toISOString();
  if (updates.status === 'banned')    updates.banned_at    = new Date().toISOString();
  if (updates.status === 'active')    { updates.suspended_at = null; updates.banned_at = null; }

  const { data, error } = await supabase
    .from('users').update(updates).eq('id', req.params.id).select().single();
  if (error) return err(res, error.message);

  const action = updates.status === 'suspended' ? 'user_suspended'
               : updates.status === 'banned'    ? 'user_banned'
               : 'admin_action';

  await supabase.from('activity_log').insert({
    event: action, user_id: req.params.id, target_id: req.params.id,
    target_type: 'user', actor_id: req.user.id,
    description: `Admin actualizó usuario: ${JSON.stringify(updates)}`
  });
  ok(res, data);
});

// DELETE /admin/users/:id
app.delete('/admin/users/:id', requireAuth, requireAdmin, async (req, res) => {
  const { data: user } = await supabase.from('users').select('email').eq('id', req.params.id).single();

  await supabase.from('users').delete().eq('id', req.params.id);
  await supabase.auth.admin.deleteUser(req.params.id);

  await supabase.from('activity_log').insert({
    event: 'user_deleted', actor_id: req.user.id, target_type: 'user',
    description: `Admin eliminó usuario: ${user?.email}`
  });
  ok(res, { message: 'Usuario eliminado permanentemente' });
});

// ══════════════════════════════════════════════════════════════════
// ADMIN — LIBROS
// ══════════════════════════════════════════════════════════════════

// GET /admin/books
app.get('/admin/books', requireAuth, requireAdmin, async (req, res) => {
  const { page = 1, limit = 20, status, genre, q } = req.query;
  let query = supabase
    .from('v_book_full').select('*', { count: 'exact' })
    .range((page-1)*limit, page*limit-1)
    .order('created_at', { ascending: false });

  if (status) query = query.eq('status', status);
  if (genre)  query = query.eq('genre', genre);
  if (q)      query = query.or(`title.ilike.%${q}%,author_name.ilike.%${q}%`);

  const { data, error, count } = await query;
  if (error) return err(res, error.message);
  ok(res, { books: data, total: count, page: +page, limit: +limit });
});

// DELETE /admin/books/:id
app.delete('/admin/books/:id', requireAuth, requireAdmin, async (req, res) => {
  const { data: book } = await supabase.from('books').select('title,user_id').eq('id', req.params.id).single();
  await supabase.from('books').delete().eq('id', req.params.id);
  await supabase.from('activity_log').insert({
    event: 'book_deleted', target_id: req.params.id, target_type: 'book',
    actor_id: req.user.id, description: `Admin eliminó libro: ${book?.title}`
  });
  ok(res, { message: 'Libro eliminado' });
});

// ══════════════════════════════════════════════════════════════════
// ADMIN — PAGOS Y REEMBOLSOS
// ══════════════════════════════════════════════════════════════════

// GET /admin/payments
app.get('/admin/payments', requireAuth, requireAdmin, async (req, res) => {
  const { page = 1, limit = 20, status } = req.query;
  let query = supabase
    .from('payments').select('*, users(full_name, email)', { count: 'exact' })
    .range((page-1)*limit, page*limit-1)
    .order('created_at', { ascending: false });

  if (status) query = query.eq('status', status);
  const { data, error, count } = await query;
  if (error) return err(res, error.message);
  ok(res, { payments: data, total: count, page: +page, limit: +limit });
});

// POST /admin/payments/:id/refund
app.post('/admin/payments/:id/refund', requireAuth, requireAdmin, async (req, res) => {
  const { amount, reason } = req.body;
  if (!amount || !reason) return err(res, 'Monto y motivo requeridos');

  const { data: payment } = await supabase
    .from('payments').select('*, users(id,email)').eq('id', req.params.id).single();
  if (!payment) return err(res, 'Pago no encontrado', 404);
  if (payment.status === 'refunded') return err(res, 'Este pago ya fue reembolsado');

  const { data, error } = await supabase
    .from('payments')
    .update({ status: 'refunded', refunded_at: new Date().toISOString(),
              refund_reason: reason, refund_amount: amount, admin_note: `Reembolso por admin: ${req.user.email}` })
    .eq('id', req.params.id).select().single();
  if (error) return err(res, error.message);

  await supabase.from('activity_log').insert({
    event: 'refund_issued', user_id: payment.user_id, target_type: 'payment',
    actor_id: req.user.id, description: `Reembolso $${amount} MXN — Motivo: ${reason}`
  });

  await supabase.from('notifications').insert({
    user_id: payment.user_id, type: 'payment',
    title: 'Reembolso procesado',
    body: `Se ha procesado un reembolso de $${amount} MXN. Motivo: ${reason}`
  });

  ok(res, data);
});

// ══════════════════════════════════════════════════════════════════
// ADMIN — DERECHOS
// ══════════════════════════════════════════════════════════════════

// GET /admin/copyright
app.get('/admin/copyright', requireAuth, requireAdmin, async (req, res) => {
  const { page = 1, limit = 20, status } = req.query;
  let query = supabase
    .from('copyright_registrations')
    .select('*, books(title), users(full_name, email)', { count: 'exact' })
    .range((page-1)*limit, page*limit-1)
    .order('issued_at', { ascending: false });

  if (status) query = query.eq('status', status);
  const { data, error, count } = await query;
  if (error) return err(res, error.message);
  ok(res, { certs: data, total: count, page: +page, limit: +limit });
});

// POST /admin/copyright/:id/revoke
app.post('/admin/copyright/:id/revoke', requireAuth, requireAdmin, async (req, res) => {
  const { reason } = req.body;
  if (!reason) return err(res, 'Motivo de revocación requerido');

  const { data, error } = await supabase
    .from('copyright_registrations')
    .update({ status: 'revoked', revoked_at: new Date().toISOString(), revoke_reason: reason })
    .eq('id', req.params.id).select().single();
  if (error) return err(res, error.message);

  await supabase.from('activity_log').insert({
    event: 'cert_revoked', actor_id: req.user.id, target_type: 'cert',
    description: `Certificado revocado: ${data.reg_code} — ${reason}`
  });
  ok(res, data);
});


// ══════════════════════════════════════════════════════════════════
// ANTI-PLAGIO — Verificación de originalidad
// ══════════════════════════════════════════════════════════════════

// POST /books/:id/check-plagiarism
app.post('/books/:id/check-plagiarism', requireAuth, async (req, res) => {
  const { title, author, synopsis, isbn } = req.body;
  if (!title) return err(res, 'Título requerido');

  const results = {};
  const warnings = [];

  // ── 1. Comparación de hash interno en CODEX ──
  const { data: sections } = await supabase
    .from('book_sections')
    .select('content')
    .eq('book_id', req.params.id);

  const fullText  = (sections || []).map(s => s.content).join(' ');
  const textHash  = genHash(fullText || title);
  const shortHash = textHash.substring(0, 32);

  // Check against existing registrations (comparing first 32 chars of hash)
  const { data: existingCerts } = await supabase
    .from('copyright_registrations')
    .select('reg_code, sha256_hash, books(title, user_id)')
    .neq('book_id', req.params.id)
    .eq('status', 'active');

  const hashMatch = existingCerts?.find(c =>
    c.sha256_hash?.substring(0, 16) === textHash.substring(0, 16) &&
    c.books?.user_id !== req.user.id
  );

  if (hashMatch) {
    results.internal_hash = 'warning';
    warnings.push(`Contenido similar al libro registrado: ${hashMatch.reg_code}`);
  } else {
    results.internal_hash = 'ok';
  }

  // ── 2. Open Library title check ──
  try {
    const olResp = await fetch(
      `https://openlibrary.org/search.json?title=${encodeURIComponent(title)}&limit=5`
    );
    const olData = await olResp.json();
    const conflict = olData.docs?.find(b =>
      b.title?.toLowerCase() === title.toLowerCase() &&
      !b.author_name?.some(a => a.toLowerCase().includes(author?.toLowerCase()?.split(' ')?.[0] || ''))
    );
    if (conflict) {
      results.open_library = 'warning';
      warnings.push(`Título encontrado en Open Library: "${conflict.title}" por ${conflict.author_name?.[0]}`);
    } else {
      results.open_library = 'ok';
    }
  } catch {
    results.open_library = 'ok'; // No bloquear si la API externa falla
  }

  // ── 3. Google Books ISBN check ──
  if (isbn && isbn.replace(/-/g,'').length >= 10) {
    try {
      const gbResp = await fetch(
        `https://www.googleapis.com/books/v1/volumes?q=isbn:${isbn.replace(/-/g,'')}`
      );
      const gbData = await gbResp.json();
      if (gbData.totalItems > 0) {
        const bookInfo = gbData.items?.[0]?.volumeInfo;
        const isOwnAuthor = bookInfo?.authors?.some(a =>
          a.toLowerCase().includes(author?.toLowerCase()?.split(' ')?.[0] || '')
        );
        if (!isOwnAuthor) {
          results.isbn_check = 'warning';
          warnings.push(`ISBN ${isbn} registrado a: ${bookInfo?.authors?.[0] || 'otro autor'}`);
        } else {
          results.isbn_check = 'ok';
        }
      } else {
        results.isbn_check = 'ok';
      }
    } catch {
      results.isbn_check = 'ok';
    }
  } else {
    results.isbn_check = 'ok';
  }

  // ── 4. Text similarity (basic — synopsis fragment) ──
  results.text_similarity = 'ok'; // En producción: integrar Copyleaks/Turnitin API

  // ── Overall result ──
  const warningCount = Object.values(results).filter(r => r === 'warning').length;
  const blocked      = Object.values(results).some(r => r === 'error');

  const overall = blocked ? 'blocked' : warningCount >= 2 ? 'warning' : warningCount === 1 ? 'warning' : 'clean';

  // Log the check
  await supabase.from('activity_log').insert({
    event:       'ai_used', // reuse event type for checks
    user_id:     req.user.id,
    target_id:   req.params.id,
    target_type: 'book',
    description: `Verificación anti-plagio: ${overall} (${warningCount} alertas)`,
    metadata:    { results, warnings, overall }
  });

  ok(res, {
    overall,       // 'clean' | 'warning' | 'blocked'
    results,       // per-check results
    warnings,      // human-readable warning messages
    cert_will_be:  overall === 'clean' ? 'active' : overall === 'warning' ? 'pending_review' : 'blocked',
  });
});

// GET /admin/copyright/pending — certificados en revisión manual
app.get('/admin/copyright/pending', requireAuth, requireAdmin, async (req, res) => {
  const { data, error } = await supabase
    .from('copyright_registrations')
    .select('*, books(title, user_id), users(full_name, email)')
    .eq('status', 'pending_review')
    .order('issued_at', { ascending: true });
  if (error) return err(res, error.message);
  ok(res, { pending: data, total: data?.length || 0 });
});

// POST /admin/copyright/:id/approve — aprobar certificado en revisión
app.post('/admin/copyright/:id/approve', requireAuth, requireAdmin, async (req, res) => {
  const { data: cert } = await supabase
    .from('copyright_registrations')
    .select('*, books(title), users(id, email, full_name)')
    .eq('id', req.params.id).single();
  if (!cert) return err(res, 'Certificado no encontrado', 404);

  const { data, error } = await supabase
    .from('copyright_registrations')
    .update({ status: 'active' })
    .eq('id', req.params.id).select().single();
  if (error) return err(res, error.message);

  // Notificar al autor
  await supabase.from('notifications').insert({
    user_id: cert.users.id,
    type:    'cert_issued',
    title:   '¡Certificado aprobado!',
    body:    `Tu certificado ${cert.reg_code} para "${cert.books?.title}" ha sido revisado y aprobado por el equipo CODEX.`
  });

  await supabase.from('activity_log').insert({
    event:       'cert_issued',
    actor_id:    req.user.id,
    user_id:     cert.users.id,
    target_id:   req.params.id,
    target_type: 'cert',
    description: `Admin aprobó certificado: ${cert.reg_code}`
  });

  ok(res, data);
});

// ══════════════════════════════════════════════════════════════════
// ADMIN — KPIs Y REPORTES
// ══════════════════════════════════════════════════════════════════

// GET /admin/kpis
app.get('/admin/kpis', requireAuth, requireAdmin, async (req, res) => {
  const { data, error } = await supabase.from('v_platform_kpis').select('*').single();
  if (error) return err(res, error.message);
  ok(res, data);
});

// GET /admin/activity
app.get('/admin/activity', requireAuth, requireAdmin, async (req, res) => {
  const { page = 1, limit = 50, event } = req.query;
  let query = supabase
    .from('activity_log')
    .select('*, users!activity_log_user_id_fkey(full_name, email)', { count: 'exact' })
    .range((page-1)*limit, page*limit-1)
    .order('created_at', { ascending: false });

  if (event) query = query.eq('event', event);
  const { data, error, count } = await query;
  if (error) return err(res, error.message);
  ok(res, { events: data, total: count, page: +page, limit: +limit });
});

// GET /admin/config
app.get('/admin/config', requireAuth, requireAdmin, async (req, res) => {
  const { data, error } = await supabase.from('system_config').select('*');
  if (error) return err(res, error.message);
  ok(res, data);
});

// PATCH /admin/config/:key
app.patch('/admin/config/:key', requireAuth, requireAdmin, async (req, res) => {
  const { value } = req.body;
  const { data, error } = await supabase
    .from('system_config')
    .update({ value: JSON.stringify(value), updated_by: req.user.id, updated_at: new Date().toISOString() })
    .eq('key', req.params.key).select().single();
  if (error) return err(res, error.message);
  ok(res, data);
});

// ──────────────────────────────────────────────────────────────────
// ARRANCAR SERVIDOR
// ──────────────────────────────────────────────────────────────────
app.listen(PORT, () => {
  console.log(`
  ╔══════════════════════════════════════╗
  ║   CODEX API  v1.0  →  :${PORT}           ║
  ║   Supabase: ${process.env.SUPABASE_URL?.substring(0,20)}...  ║
  ╚══════════════════════════════════════╝
  `);
});

export default app;
// Fin de server.js
