# CODEX — Plataforma Editorial

> Publica tu libro con derechos de autor registrados, diseño editorial profesional y distribución digital en minutos.

---

## Índice

1. [Descripción](#descripción)
2. [Stack tecnológico](#stack-tecnológico)
3. [Estructura del proyecto](#estructura-del-proyecto)
4. [Requisitos previos](#requisitos-previos)
5. [Instalación rápida](#instalación-rápida)
6. [Configuración de Supabase](#configuración-de-supabase)
7. [Variables de entorno](#variables-de-entorno)
8. [Correr en desarrollo](#correr-en-desarrollo)
9. [Módulos del sistema](#módulos-del-sistema)
10. [API — Endpoints](#api--endpoints)
11. [Base de datos](#base-de-datos)
12. [Despliegue en producción](#despliegue-en-producción)
13. [Credenciales de prueba](#credenciales-de-prueba)
14. [Roadmap](#roadmap)

---

## Descripción

CODEX es una plataforma editorial completa que permite a autores:

- Redactar y estructurar su libro en un editor por capítulos
- Mejorar el texto con inteligencia artificial (Claude AI)
- Generar un PDF profesional listo para imprenta
- Registrar derechos de autor con certificado y hash SHA-256
- Gestionar su cuenta, plan y publicaciones

El sistema incluye un panel de administración con control total sobre usuarios, libros, pagos y reportes.

---

## Stack tecnológico

| Capa           | Tecnología                                  |
| -------------- | ------------------------------------------- |
| Frontend       | HTML / CSS / JavaScript vanilla (SPA)       |
| Backend        | Node.js + Express                           |
| Base de datos  | PostgreSQL via Supabase                     |
| Autenticación  | Supabase Auth + JWT                         |
| Almacenamiento | Supabase Storage                            |
| IA             | Anthropic Claude (claude-sonnet-4-20250514) |
| PDF            | jsPDF (cliente)                             |
| Pagos          | Stripe (producción)                         |

---

## Estructura del proyecto

```
codex/
├── index.html              ← SPA entry point (router + auth)
├── codex-api.js            ← API REST (Express + Supabase)
├── package.json
├── .env                    ← Variables de entorno (NO subir a git)
├── .env.example            ← Plantilla de variables
├── .gitignore
│
├── views/                  ← Vistas cargadas dinámicamente
│   ├── platform.html       ← Flujo de publicación (5 pasos)
│   ├── generator.html      ← Editor + IA + exportación PDF
│   ├── admin.html          ← Panel de administración
│   └── profile.html        ← Perfil de usuario
│
├── db/
│   ├── codex-schema.sql    ← Esquema completo PostgreSQL
│   └── codex-seeds.sql     ← Datos de prueba
│
├── assets/
│   └── codex-diagram.html  ← Diagrama ERD interactivo
│
└── .vscode/
    ├── settings.json       ← Config del proyecto para VS Code
    └── extensions.json     ← Extensiones recomendadas
```

---

## Requisitos previos

- **Node.js** v18 o superior — [nodejs.org](https://nodejs.org)
- **VS Code** — [code.visualstudio.com](https://code.visualstudio.com)
- **Cuenta Supabase** (gratis) — [supabase.com](https://supabase.com)
- **Cuenta Anthropic** (para IA) — [console.anthropic.com](https://console.anthropic.com)

---

## Instalación rápida

```bash
# 1. Clonar o descargar el proyecto
git clone https://github.com/tuusuario/codex.git
cd codex

# 2. Instalar dependencias
npm install

# 3. Copiar variables de entorno
cp .env.example .env
# → Editar .env con tus claves reales

# 4. Subir el esquema a Supabase (ver sección siguiente)

# 5. Correr el servidor
npm run dev
```

---

## Configuración de Supabase

### Crear el proyecto

1. Ir a [supabase.com](https://supabase.com) → **New project**
2. Elegir nombre, contraseña y región (preferiblemente `South America`)
3. Esperar ~2 minutos a que el proyecto arranque

### Subir el esquema

1. Panel de Supabase → **SQL Editor** → **New query**
2. Pegar el contenido de `db/codex-schema.sql`
3. Clic en **Run** (ejecutar todo)
4. Repetir con `db/codex-seeds.sql` para datos de prueba

### Obtener las claves

Panel de Supabase → **Settings** → **API**

```
Project URL     → SUPABASE_URL
anon / public   → SUPABASE_ANON_KEY
service_role    → SUPABASE_SERVICE_KEY  ← solo en backend
```

### Conectar SQLTools en VS Code

1. `Ctrl+Shift+P` → **SQLTools: Add New Connection**
2. Driver: **PostgreSQL**
3. Datos en: **Settings → Database → Connection string**

```
Host:     db.XXXX.supabase.co
Port:     5432
Database: postgres
User:     postgres
Password: (la que pusiste al crear el proyecto)
```

---

## Variables de entorno

Copia `.env.example` como `.env` y completa los valores:

| Variable               | Descripción                      | Dónde obtenerla                      |
| ---------------------- | -------------------------------- | ------------------------------------ |
| `SUPABASE_URL`         | URL del proyecto                 | Supabase → Settings → API            |
| `SUPABASE_SERVICE_KEY` | Clave de servicio (solo backend) | Supabase → Settings → API            |
| `SUPABASE_ANON_KEY`    | Clave pública (frontend)         | Supabase → Settings → API            |
| `ANTHROPIC_API_KEY`    | Clave de Claude AI               | console.anthropic.com                |
| `PORT`                 | Puerto del servidor              | Por defecto: `3000`                  |
| `FRONTEND_URL`         | URL del frontend                 | Por defecto: `http://127.0.0.1:5500` |
| `JWT_SECRET`           | Secreto para tokens              | Generado aleatoriamente              |

---

## Correr en desarrollo

Necesitas **dos terminales** en VS Code (`Ctrl+ñ` para abrir, `+` para nueva):

### Terminal 1 — Backend

```bash
npm run dev
# Usa --watch de Node.js: se reinicia automáticamente al guardar
# → CODEX API v1.0 → :3000
```

### Terminal 2 — Frontend

```bash
# Opción A: desde la terminal
npx live-server --port=5500

# Opción B: desde VS Code
# Click derecho en index.html → "Open with Live Server"
# → http://127.0.0.1:5500
```

### Verificar que funciona

```bash
# Health check de la API
curl http://localhost:3000/health

# Respuesta esperada:
# { "ok": true, "data": { "db": "supabase", "uptime": 12.3 } }
```

---

## Módulos del sistema

### Autenticación (`index.html`)

- Login con email + contraseña
- Registro de nuevos usuarios
- OAuth: Google, Facebook, Apple
- Recuperación de contraseña con código de 6 dígitos
- Sesión persistente con `localStorage`
- Protección de rutas por rol (`author` / `admin`)

### Flujo de Publicación (`views/platform.html`)

5 pasos guiados:

1. **Datos del libro** — título, autor, sinopsis, dedicatoria
2. **Contenido** — subida de manuscrito, gestión de capítulos, imágenes
3. **Diseño** — formato de página, portada, tipografía, colores
4. **Derechos** — licencia, ISBN, marca de agua, certificado
5. **Revisión y generación** — PDF final descargable

### Generador con IA (`views/generator.html`)

- Editor por secciones con pestañas (portada, legal, índice, capítulos)
- 6 modos de mejora con Claude AI: mejorar, expandir, reescribir, tono editorial, condensar, instrucción libre
- Vista previa del libro en tiempo real
- Configuración tipográfica completa
- Exportación PDF profesional con jsPDF
- Certificado de autoría incluido en el PDF

### Panel de Administración (`views/admin.html`)

- Dashboard con KPIs y gráficos
- Gestión de usuarios: editar, suspender, banear, eliminar
- Catálogo de libros con filtros
- Control de pagos y reembolsos
- Registro de certificados de derechos
- 6 tipos de reportes exportables
- Log de auditoría completo
- Configuración global del sistema

### Perfil de Usuario (`views/profile.html`)

- Datos personales y seudónimo
- Seguridad: cambio de contraseña, 2FA
- Preferencias de notificaciones
- Plan y facturación

---

## API — Endpoints

Base URL: `http://localhost:3000`

### Auth

| Método | Ruta             | Descripción                     |
| ------ | ---------------- | ------------------------------- |
| `POST` | `/auth/register` | Crear cuenta                    |
| `POST` | `/auth/login`    | Iniciar sesión → devuelve token |
| `POST` | `/auth/logout`   | Cerrar sesión                   |
| `POST` | `/auth/refresh`  | Renovar token                   |
| `POST` | `/auth/recover`  | Recuperar contraseña            |

### Usuarios

| Método  | Ruta                      | Descripción               |
| ------- | ------------------------- | ------------------------- |
| `GET`   | `/users/me`               | Perfil del usuario actual |
| `PATCH` | `/users/me`               | Actualizar perfil         |
| `GET`   | `/users/me/notifications` | Notificaciones            |

### Libros

| Método   | Ruta                          | Descripción                    |
| -------- | ----------------------------- | ------------------------------ |
| `GET`    | `/books`                      | Lista de libros del usuario    |
| `POST`   | `/books`                      | Crear libro                    |
| `GET`    | `/books/:id`                  | Obtener libro con secciones    |
| `PATCH`  | `/books/:id`                  | Actualizar libro               |
| `POST`   | `/books/:id/publish`          | Publicar y generar certificado |
| `DELETE` | `/books/:id`                  | Eliminar libro                 |
| `GET`    | `/books/:id/sections`         | Secciones del libro            |
| `POST`   | `/books/:id/sections`         | Añadir sección                 |
| `PATCH`  | `/books/:bookId/sections/:id` | Editar sección                 |
| `DELETE` | `/books/:bookId/sections/:id` | Eliminar sección               |

### IA

| Método | Ruta          | Descripción                |
| ------ | ------------- | -------------------------- |
| `POST` | `/ai/improve` | Mejorar texto con Claude   |
| `GET`  | `/ai/quota`   | Cuota de tokens disponible |

### Derechos

| Método | Ruta                         | Descripción             |
| ------ | ---------------------------- | ----------------------- |
| `GET`  | `/copyright/:bookId`         | Certificado de un libro |
| `POST` | `/copyright/:bookId/dispute` | Presentar disputa       |

### Pagos

| Método | Ruta                     | Descripción        |
| ------ | ------------------------ | ------------------ |
| `GET`  | `/payments`              | Historial de pagos |
| `GET`  | `/subscriptions/me`      | Suscripción activa |
| `POST` | `/subscriptions/upgrade` | Cambiar de plan    |

### Admin (requiere rol admin)

| Método   | Ruta                          | Descripción                 |
| -------- | ----------------------------- | --------------------------- |
| `GET`    | `/admin/users`                | Todos los usuarios          |
| `PATCH`  | `/admin/users/:id`            | Editar / suspender / banear |
| `DELETE` | `/admin/users/:id`            | Eliminar usuario            |
| `GET`    | `/admin/books`                | Todos los libros            |
| `DELETE` | `/admin/books/:id`            | Eliminar libro              |
| `GET`    | `/admin/payments`             | Todas las transacciones     |
| `POST`   | `/admin/payments/:id/refund`  | Emitir reembolso            |
| `GET`    | `/admin/copyright`            | Todos los certificados      |
| `POST`   | `/admin/copyright/:id/revoke` | Revocar certificado         |
| `GET`    | `/admin/kpis`                 | KPIs del dashboard          |
| `GET`    | `/admin/activity`             | Log de actividad            |
| `GET`    | `/admin/config`               | Configuración del sistema   |
| `PATCH`  | `/admin/config/:key`          | Actualizar configuración    |

### Probar con REST Client

Crea `api.http` en la raíz y usa la extensión REST Client de VS Code:

```http
@base = http://localhost:3000
@token = PEGAR_TOKEN_DEL_LOGIN

### Login
POST {{base}}/auth/login
Content-Type: application/json

{ "email": "carlos.mendoza@email.com", "password": "Autor2026!" }

### Mis libros
GET {{base}}/books
Authorization: Bearer {{token}}

### Mejorar texto con IA
POST {{base}}/ai/improve
Authorization: Bearer {{token}}
Content-Type: application/json

{ "text": "El cielo era azul.", "action": "improve" }
```

---

## Base de datos

### Tablas principales

| Tabla                     | Descripción                |
| ------------------------- | -------------------------- |
| `users`                   | Usuarios registrados       |
| `oauth_accounts`          | Cuentas OAuth vinculadas   |
| `sessions`                | Sesiones activas           |
| `subscriptions`           | Suscripciones por usuario  |
| `payments`                | Transacciones y reembolsos |
| `books`                   | Libros de cada autor       |
| `book_sections`           | Capítulos y secciones      |
| `book_files`              | Archivos adjuntos          |
| `copyright_registrations` | Certificados de derechos   |
| `copyright_disputes`      | Disputas de autoría        |
| `ai_usage`                | Historial de uso de IA     |
| `ai_quotas`               | Cuota diaria de tokens     |
| `notifications`           | Notificaciones por usuario |
| `activity_log`            | Auditoría completa         |
| `system_config`           | Parámetros globales        |

### Vistas útiles

| Vista             | Descripción                        |
| ----------------- | ---------------------------------- |
| `v_user_summary`  | Usuario con estadísticas agregadas |
| `v_platform_kpis` | KPIs del dashboard admin           |
| `v_book_full`     | Libro con autor y certificado      |

### Diagrama ERD

Abrir `assets/codex-diagram.html` en el navegador para ver el diagrama interactivo con todas las relaciones.

---

## Despliegue en producción

### Backend en Railway / Render

```bash
# Agregar variables de entorno en el panel del proveedor
# Cambiar NODE_ENV=production en .env
# El servidor ya usa process.env.PORT automáticamente
```

### Frontend en Vercel / Netlify

```bash
# Subir solo los archivos HTML/CSS/JS
# No subir: .env, node_modules, db/
# Configurar FRONTEND_URL en el backend con la URL de producción
```

### `.gitignore` recomendado

```
node_modules/
.env
*.log
.DS_Store
```

---

## Credenciales de prueba

Disponibles tras ejecutar `codex-seeds.sql`:

| Rol             | Email                    | Contraseña |
| --------------- | ------------------------ | ---------- |
| Super Admin     | admin@codex.com          | Admin2026! |
| Moderador       | moderador@codex.com      | Mod2026!   |
| Autor Pro       | carlos.mendoza@email.com | Autor2026! |
| Autor Pro       | sofia.torres@email.com   | Autor2026! |
| Autor Editorial | marco.delgado@email.com  | Autor2026! |
| Autor Gratuito  | lucia.vargas@gmail.com   | Lucia2026! |

> En el frontend demo: cualquier email que contenga "admin" entra como administrador. Cualquier otro email entra como autor.

---

## Roadmap

- [x] Sistema de autenticación completo
- [x] Flujo de publicación en 5 pasos
- [x] Generador de libro con IA (Claude)
- [x] Exportación PDF profesional
- [x] Certificados de derechos de autor
- [x] Panel de administración completo
- [x] API REST con Supabase
- [x] Esquema de base de datos PostgreSQL
- [ ] Integración real con Stripe
- [ ] Notificaciones por email (Resend)
- [ ] Subida real de archivos a Supabase Storage
- [ ] App móvil (React Native)
- [ ] Marketplace de libros publicados
- [ ] Estadísticas de descargas por autor

---

## Licencia

© 2026 CODEX — Plataforma Editorial. Todos los derechos reservados.
