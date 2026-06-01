-- ══════════════════════════════════════════════════════════════════
--  CODEX — Seeds de Prueba (datos realistas)
--  Ejecutar DESPUÉS de schema.sql
-- ══════════════════════════════════════════════════════════════════

-- Desactivar triggers temporalmente para seeds limpios
SET session_replication_role = replica;

-- ──────────────────────────────────────────────────────────────────
-- USUARIOS
-- ──────────────────────────────────────────────────────────────────
INSERT INTO users (id, email, password_hash, full_name, pen_name, bio, country, role, status, plan, email_verified, last_login_at, created_at) VALUES

-- Admin
('00000000-0000-0000-0000-000000000001',
 'admin@codex.com',
 crypt('Admin2026!', gen_salt('bf')),
 'Super Administrador', NULL,
 'Administrador principal de la plataforma CODEX.',
 'México', 'superadmin', 'active', 'editorial', TRUE,
 NOW() - INTERVAL '2 hours', NOW() - INTERVAL '180 days'),

-- Admin secundario
('00000000-0000-0000-0000-000000000002',
 'moderador@codex.com',
 crypt('Mod2026!', gen_salt('bf')),
 'Ana Ruiz Moderadora', NULL, NULL,
 'México', 'admin', 'active', 'editorial', TRUE,
 NOW() - INTERVAL '1 day', NOW() - INTERVAL '90 days'),

-- Autores Pro
('00000000-0000-0000-0000-000000000003',
 'carlos.mendoza@email.com',
 crypt('Autor2026!', gen_salt('bf')),
 'Carlos Mendoza', 'C. Mendoza',
 'Escritor mexicano de ciencia ficción y literatura fantástica. Tres novelas publicadas.',
 'México', 'author', 'active', 'pro', TRUE,
 NOW() - INTERVAL '3 hours', NOW() - INTERVAL '120 days'),

('00000000-0000-0000-0000-000000000004',
 'sofia.torres@email.com',
 crypt('Autor2026!', gen_salt('bf')),
 'Sofía Torres Vega', 'Sofia T.',
 'Poeta y ensayista colombiana. Ganadora del Premio Iberoamericano de Poesía 2024.',
 'Colombia', 'author', 'active', 'pro', TRUE,
 NOW() - INTERVAL '1 day', NOW() - INTERVAL '200 days'),

('00000000-0000-0000-0000-000000000005',
 'marco.delgado@email.com',
 crypt('Autor2026!', gen_salt('bf')),
 'Marco Delgado Fuentes', NULL,
 'Periodista y escritor argentino especializado en ensayo político.',
 'Argentina', 'author', 'active', 'editorial', TRUE,
 NOW() - INTERVAL '5 hours', NOW() - INTERVAL '300 days'),

-- Autores gratuitos
('00000000-0000-0000-0000-000000000006',
 'lucia.vargas@gmail.com',
 crypt('Lucia2026!', gen_salt('bf')),
 'Lucía Vargas', NULL, NULL,
 'Chile', 'author', 'active', 'free', TRUE,
 NOW() - INTERVAL '2 days', NOW() - INTERVAL '30 days'),

('00000000-0000-0000-0000-000000000007',
 'rodrigo.perez@hotmail.com',
 crypt('Rod2026!', gen_salt('bf')),
 'Rodrigo Pérez', NULL, NULL,
 'Perú', 'author', 'active', 'free', FALSE,
 NULL, NOW() - INTERVAL '5 days'),

-- Usuario suspendido
('00000000-0000-0000-0000-000000000008',
 'usuario.suspendido@email.com',
 crypt('Pass2026!', gen_salt('bf')),
 'Usuario Suspendido', NULL, NULL,
 'Venezuela', 'author', 'suspended', 'free', TRUE,
 NOW() - INTERVAL '10 days',
 NOW() - INTERVAL '60 days'),

-- Usuario baneado
('00000000-0000-0000-0000-000000000009',
 'usuario.baneado@email.com',
 crypt('Pass2026!', gen_salt('bf')),
 'Usuario Baneado', NULL, NULL,
 'España', 'author', 'banned', 'free', TRUE,
 NOW() - INTERVAL '30 days',
 NOW() - INTERVAL '90 days');

-- Actualizar estados de suspensión/ban
UPDATE users SET suspended_at = NOW() - INTERVAL '5 days',
  suspended_reason = 'Múltiples reportes de contenido duplicado'
WHERE id = '00000000-0000-0000-0000-000000000008';

UPDATE users SET banned_at = NOW() - INTERVAL '20 days',
  banned_reason = 'Violación reiterada de términos de servicio y fraude verificado'
WHERE id = '00000000-0000-0000-0000-000000000009';

-- ──────────────────────────────────────────────────────────────────
-- SUSCRIPCIONES
-- ──────────────────────────────────────────────────────────────────
INSERT INTO subscriptions (user_id, plan, status, price_mxn, billing_cycle, current_period_start, current_period_end) VALUES
('00000000-0000-0000-0000-000000000003', 'pro',       'active', 990.00,  'monthly', NOW() - INTERVAL '15 days', NOW() + INTERVAL '15 days'),
('00000000-0000-0000-0000-000000000004', 'pro',       'active', 990.00,  'monthly', NOW() - INTERVAL '5 days',  NOW() + INTERVAL '25 days'),
('00000000-0000-0000-0000-000000000005', 'editorial', 'active', 2990.00, 'monthly', NOW() - INTERVAL '20 days', NOW() + INTERVAL '10 days');

-- ──────────────────────────────────────────────────────────────────
-- PAGOS
-- ──────────────────────────────────────────────────────────────────
INSERT INTO payments (user_id, amount_mxn, method, status, description, created_at) VALUES
('00000000-0000-0000-0000-000000000003', 990.00,  'card',     'paid',     'Suscripción Pro — Abril 2026',     NOW() - INTERVAL '15 days'),
('00000000-0000-0000-0000-000000000003', 990.00,  'card',     'paid',     'Suscripción Pro — Marzo 2026',     NOW() - INTERVAL '45 days'),
('00000000-0000-0000-0000-000000000004', 990.00,  'paypal',   'paid',     'Suscripción Pro — Abril 2026',     NOW() - INTERVAL '5 days'),
('00000000-0000-0000-0000-000000000005', 2990.00, 'card',     'paid',     'Suscripción Editorial — Abril 2026', NOW() - INTERVAL '20 days'),
('00000000-0000-0000-0000-000000000005', 2990.00, 'card',     'paid',     'Suscripción Editorial — Marzo 2026', NOW() - INTERVAL '50 days'),
('00000000-0000-0000-0000-000000000006', 990.00,  'oxxo',     'pending',  'Suscripción Pro — pendiente',      NOW() - INTERVAL '2 days'),
('00000000-0000-0000-0000-000000000007', 990.00,  'card',     'failed',   'Pago fallido — tarjeta rechazada', NOW() - INTERVAL '3 days'),
('00000000-0000-0000-0000-000000000008', 990.00,  'transfer', 'refunded', 'Reembolso por suspensión de cuenta', NOW() - INTERVAL '4 days');

-- ──────────────────────────────────────────────────────────────────
-- LIBROS
-- ──────────────────────────────────────────────────────────────────
INSERT INTO books (id, user_id, title, subtitle, synopsis, keywords, genre, status, page_format, cover_style, pub_year, word_count, page_count, download_count, published_at, created_at) VALUES

('10000000-0000-0000-0000-000000000001',
 '00000000-0000-0000-0000-000000000003',
 'El Umbral de las Estrellas',
 'Una historia de luz y tiempo',
 'Valentina, astrónoma solitaria, recibe una señal desde el espacio que cambia para siempre su comprensión del universo.',
 ARRAY['ciencia ficción','cosmos','tiempo','misterio'],
 'novel', 'published', 'a4', 'clasica', 2026,
 72400, 248, 847, NOW() - INTERVAL '30 days', NOW() - INTERVAL '90 days'),

('10000000-0000-0000-0000-000000000002',
 '00000000-0000-0000-0000-000000000003',
 'Crónicas del Viento',
 NULL,
 'Colección de poemas sobre la naturaleza y la memoria.',
 ARRAY['poesía','naturaleza','memoria'],
 'poetry', 'draft', 'bolsillo', 'minimalista', 2026,
 8200, NULL, 0, NULL, NOW() - INTERVAL '14 days'),

('10000000-0000-0000-0000-000000000003',
 '00000000-0000-0000-0000-000000000004',
 'Cartografía del Silencio',
 'Poemas de la ausencia',
 'Una exploración poética del duelo y la reconstrucción del yo tras la pérdida.',
 ARRAY['poesía','duelo','silencio','identidad'],
 'poetry', 'published', 'a5', 'editorial', 2025,
 14300, 92, 1240, NOW() - INTERVAL '60 days', NOW() - INTERVAL '120 days'),

('10000000-0000-0000-0000-000000000004',
 '00000000-0000-0000-0000-000000000005',
 'El Estado y la Pantalla',
 'Poder, algoritmos y democracia en el siglo XXI',
 'Un análisis crítico de cómo las plataformas digitales están redefiniendo las estructuras de poder político.',
 ARRAY['política','tecnología','democracia','ensayo'],
 'essay', 'published', 'carta', 'clasica', 2026,
 98700, 312, 2180, NOW() - INTERVAL '45 days', NOW() - INTERVAL '180 days'),

('10000000-0000-0000-0000-000000000005',
 '00000000-0000-0000-0000-000000000006',
 'Manual de Diseño Editorial',
 'Guía práctica para diseñadores',
 'Todo lo que necesitas saber para diseñar libros de alta calidad.',
 ARRAY['diseño','editorial','tipografía','manual'],
 'manual', 'processing', 'carta', 'minimalista', 2026,
 34500, NULL, 0, NULL, NOW() - INTERVAL '2 hours');

-- ──────────────────────────────────────────────────────────────────
-- SECCIONES DE LIBROS
-- ──────────────────────────────────────────────────────────────────
INSERT INTO book_sections (book_id, position, type, title, content, word_count, ai_improved) VALUES

-- El Umbral de las Estrellas
('10000000-0000-0000-0000-000000000001', 0, 'cover', 'El Umbral de las Estrellas', '', 0, FALSE),
('10000000-0000-0000-0000-000000000001', 1, 'legal', 'Página Legal', '© 2026 Carlos Mendoza. Todos los derechos reservados. Registro CODEX: CDX-2026-AB12F3', 14, FALSE),
('10000000-0000-0000-0000-000000000001', 2, 'toc', 'Índice', '', 0, FALSE),
('10000000-0000-0000-0000-000000000001', 3, 'intro', 'Introducción',
 'Este libro nació de una pregunta simple: ¿qué hay más allá de lo que podemos ver? A lo largo de estas páginas, el lector encontrará no solo una historia, sino una invitación a repensar los límites de la realidad y el tiempo.',
 44, TRUE),
('10000000-0000-0000-0000-000000000001', 4, 'chapter', 'La Luz que Llegó Tarde',
 'El observatorio estaba construido sobre el único cerro de la ciudad que aún resistía la contaminación lumínica. Desde allí, si uno se acostaba sobre la piedra fría y esperaba lo suficiente, las estrellas dejaban de ser puntos y comenzaban a ser preguntas.',
 52, TRUE),
('10000000-0000-0000-0000-000000000001', 5, 'chapter', 'El Archivo del Tiempo',
 'Tres días después, llegó el mensaje. No por correo electrónico ni por ninguno de los canales habituales, sino grabado en la frecuencia de radio que nadie monitoreaba porque todos habían asumido que estaba muerta.',
 38, FALSE),
('10000000-0000-0000-0000-000000000001', 6, 'bibliography', 'Bibliografía',
 'Asimov, I. (1951). Foundation. Gnome Press. Hawking, S. (1988). A Brief History of Time. Bantam Books.',
 18, FALSE);

-- ──────────────────────────────────────────────────────────────────
-- CERTIFICADOS DE DERECHOS
-- ──────────────────────────────────────────────────────────────────
INSERT INTO copyright_registrations (book_id, user_id, reg_code, license, sha256_hash, fingerprint, cert_pdf_url, status, issued_at) VALUES

('10000000-0000-0000-0000-000000000001',
 '00000000-0000-0000-0000-000000000003',
 'CDX-2026-AB12F3', 'all_rights',
 'a3f8c2d1e4b7a9f0c3d6e8b1a4f7c2d5e8b3a6f9c0d3e6b9a2f5c8d1e4b7a0',
 'CODEX-WM-2026-003-AB12F3',
 'https://storage.codex.com/certs/CDX-2026-AB12F3.pdf',
 'active', NOW() - INTERVAL '30 days'),

('10000000-0000-0000-0000-000000000003',
 '00000000-0000-0000-0000-000000000004',
 'CDX-2026-CF84A1', 'cc_by_nc',
 'b4e9d2f0a5c8b3e6d9f2a7c0b5e8d1f4a9c2b7e0d3f6a1c4b9e2d5f8a3c6b1',
 'CODEX-WM-2026-004-CF84A1',
 'https://storage.codex.com/certs/CDX-2026-CF84A1.pdf',
 'active', NOW() - INTERVAL '60 days'),

('10000000-0000-0000-0000-000000000004',
 '00000000-0000-0000-0000-000000000005',
 'CDX-2026-D7E2B9', 'all_rights',
 'c5f0e3a8d2b7f0c5e8a3d6b1f4c9e2a7d0b5f8c3e6a1d4b9f2c7e0a5d8b3f6',
 'CODEX-WM-2026-005-D7E2B9',
 'https://storage.codex.com/certs/CDX-2026-D7E2B9.pdf',
 'active', NOW() - INTERVAL '45 days');

-- ──────────────────────────────────────────────────────────────────
-- USO DE IA
-- ──────────────────────────────────────────────────────────────────
INSERT INTO ai_usage (user_id, book_id, action, prompt_tokens, completion_tokens, total_tokens, success, created_at) VALUES
('00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'improve',   420, 580, 1000, TRUE, NOW() - INTERVAL '85 days'),
('00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'expand',    380, 720, 1100, TRUE, NOW() - INTERVAL '82 days'),
('00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'formal',    290, 410, 700,  TRUE, NOW() - INTERVAL '80 days'),
('00000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000003', 'improve',   510, 690, 1200, TRUE, NOW() - INTERVAL '115 days'),
('00000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000003', 'rewrite',   440, 560, 1000, TRUE, NOW() - INTERVAL '110 days'),
('00000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000004', 'summarize', 880, 320, 1200, TRUE, NOW() - INTERVAL '170 days'),
('00000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000005', 'improve',   340, 460, 800,  TRUE, NOW() - INTERVAL '1 day'),
('00000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000005', 'expand',    290, 510, 800,  FALSE, NOW() - INTERVAL '20 hours');

-- Cuotas IA
INSERT INTO ai_quotas (user_id, date, tokens_used, limit_tokens) VALUES
('00000000-0000-0000-0000-000000000003', CURRENT_DATE, 1800, 50000),
('00000000-0000-0000-0000-000000000004', CURRENT_DATE, 2200, 50000),
('00000000-0000-0000-0000-000000000005', CURRENT_DATE, 1200, 100000),
('00000000-0000-0000-0000-000000000006', CURRENT_DATE, 1600, 5000),
('00000000-0000-0000-0000-000000000007', CURRENT_DATE, 0,    5000);

-- ──────────────────────────────────────────────────────────────────
-- NOTIFICACIONES
-- ──────────────────────────────────────────────────────────────────
INSERT INTO notifications (user_id, type, title, body, read, created_at) VALUES
('00000000-0000-0000-0000-000000000003', 'book_ready',   '¡Tu libro está listo!',           '"El Umbral de las Estrellas" ha sido generado y está disponible para descarga.', TRUE,  NOW() - INTERVAL '30 days'),
('00000000-0000-0000-0000-000000000003', 'cert_issued',  'Certificado de autoría emitido',   'Tu certificado CDX-2026-AB12F3 ha sido registrado exitosamente.',              TRUE,  NOW() - INTERVAL '30 days'),
('00000000-0000-0000-0000-000000000003', 'payment',      'Pago confirmado',                  'Tu suscripción Pro ha sido renovada por $990 MXN.',                           FALSE, NOW() - INTERVAL '15 days'),
('00000000-0000-0000-0000-000000000004', 'book_ready',   '¡Tu libro está listo!',           '"Cartografía del Silencio" está disponible para descarga.',                    TRUE,  NOW() - INTERVAL '60 days'),
('00000000-0000-0000-0000-000000000004', 'cert_issued',  'Certificado de autoría emitido',   'Tu certificado CDX-2026-CF84A1 ha sido registrado.',                           TRUE,  NOW() - INTERVAL '60 days'),
('00000000-0000-0000-0000-000000000006', 'system',       'Bienvenida a CODEX',               '¡Gracias por registrarte! Explora el generador de libros con IA.',            FALSE, NOW() - INTERVAL '30 days'),
('00000000-0000-0000-0000-000000000006', 'payment',      'Pago pendiente',                   'Tu pago de $990 MXN está pendiente. Complétalo para activar tu plan Pro.',     FALSE, NOW() - INTERVAL '2 days');

-- ──────────────────────────────────────────────────────────────────
-- LOG DE ACTIVIDAD
-- ──────────────────────────────────────────────────────────────────
INSERT INTO activity_log (event, user_id, target_id, target_type, actor_id, description, created_at) VALUES
('user_register',   '00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000003', 'user', NULL, 'Nuevo registro: carlos.mendoza@email.com', NOW() - INTERVAL '120 days'),
('user_register',   '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000004', 'user', NULL, 'Nuevo registro: sofia.torres@email.com',   NOW() - INTERVAL '200 days'),
('book_created',    '00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'book', NULL, 'Libro creado: El Umbral de las Estrellas', NOW() - INTERVAL '90 days'),
('book_published',  '00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'book', NULL, 'Libro publicado: El Umbral de las Estrellas', NOW() - INTERVAL '30 days'),
('cert_issued',     '00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'book', NULL, 'Certificado emitido: CDX-2026-AB12F3',      NOW() - INTERVAL '30 days'),
('payment_received','00000000-0000-0000-0000-000000000003', NULL, 'payment', NULL, 'Pago $990 MXN recibido — Plan Pro',                  NOW() - INTERVAL '15 days'),
('user_suspended',  '00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000008', 'user', '00000000-0000-0000-0000-000000000001', 'Usuario suspendido por admin: contenido duplicado', NOW() - INTERVAL '5 days'),
('user_banned',     '00000000-0000-0000-0000-000000000009', '00000000-0000-0000-0000-000000000009', 'user', '00000000-0000-0000-0000-000000000001', 'Usuario baneado: fraude verificado',                 NOW() - INTERVAL '20 days'),
('ai_used',         '00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'book', NULL, 'IA utilizada: improve — 1000 tokens',        NOW() - INTERVAL '85 days'),
('system',          NULL, NULL, NULL, NULL, 'Respaldo automático de base de datos completado',        NOW() - INTERVAL '1 day');

-- Reactivar triggers
SET session_replication_role = DEFAULT;

-- ══════════════════════════════════════════════════════════════════
--  FIN DE SEEDS
-- ══════════════════════════════════════════════════════════════════
