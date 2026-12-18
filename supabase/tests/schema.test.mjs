// Pruebas del esquema contra un PostgreSQL real (PGlite, sin Docker).
// Emula lo que Supabase aporta: roles anon/authenticated, auth.users y auth.uid().
import { PGlite } from '@electric-sql/pglite';
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

// Aplica las migraciones de supabase/migrations, en orden. La última
// (progreso por plan) se aplica aparte para probar que conserva lo aprendido
// con el esquema anterior.
const migrationsDir = fileURLToPath(new URL('../migrations/', import.meta.url));
const migrationFiles = readdirSync(migrationsDir).filter((f) => f.endsWith('.sql')).sort();
const progressFile = migrationFiles.find((f) => f.includes('plan_word_progress'));
const read = (f) => readFileSync(join(migrationsDir, f), 'utf8');
const progressAt = migrationFiles.indexOf(progressFile);
const migration = migrationFiles.slice(0, progressAt).map(read).join('\n');
const laterMigrations = migrationFiles.slice(progressAt + 1).map(read).join('\n');

const db = new PGlite();

// --- Emulación mínima de Supabase: roles, auth.users, auth.uid() y privilegios por defecto.
await db.exec(`
  create role anon nologin;
  create role authenticated nologin;
  create role service_role nologin bypassrls;
  create schema auth;
  create table auth.users (id uuid primary key default gen_random_uuid(), email text);
  create function auth.uid() returns uuid language sql stable as $$
    select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
  $$;
  grant usage on schema public, auth to anon, authenticated, service_role;
  grant execute on function auth.uid() to anon, authenticated, service_role;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
`);

let passed = 0;
let failed = 0;
function check(name, ok, extra = '') {
  if (ok) { passed++; console.log(`  ok   ${name}`); }
  else { failed++; console.log(`  FAIL ${name} ${extra}`); }
}

async function run(role, userId, sql, params = []) {
  await db.exec(`reset role; select set_config('request.jwt.claim.sub', '${userId ?? ''}', false); set role ${role};`);
  try { return { rows: (await db.query(sql, params)).rows }; }
  catch (e) { return { error: e }; }
  finally { await db.exec('reset role'); }
}
const asUser = (id, sql, p) => run('authenticated', id, sql, p);
const asAnon = (sql, p) => run('anon', null, sql, p);

// --- 1. Las migraciones se aplican sin errores.
await db.exec(migration);
// Progreso con el esquema anterior (una marca por palabra, compartida entre planes).
const LEGACY = '55555555-5555-5555-5555-555555555555';
await db.exec(`insert into auth.users (id, email) values ('${LEGACY}', 'legacy@x.com');
  insert into public.learned_words (user_id, word_id) values ('${LEGACY}', 'house')`);
await db.exec(read(progressFile));
await db.exec(laterMigrations);
check('las migraciones se aplican completas', true);
{
  const plansWithHouse = (await db.query(`select count(distinct plan_id)::int n from public.plan_words where word_id = 'house'`)).rows[0].n;
  const migrated = (await db.query(`select count(*)::int n from public.plan_word_progress
    where user_id = '${LEGACY}' and word_id = 'house' and status = 'learned'`)).rows[0].n;
  check('lo aprendido antes se conserva como aprendido en cada plan que incluye la palabra',
    plansWithHouse > 1 && migrated === plansWithHouse, `planes=${plansWithHouse} migradas=${migrated}`);
  const gone = (await db.query(`select count(*)::int n from pg_class where relname = 'learned_words'`)).rows[0].n;
  check('la tabla anterior learned_words ya no existe', gone === 0);
  await db.exec(`delete from auth.users where id = '${LEGACY}'`);
}

const [A, B] = ['11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222'];
await db.exec(`insert into auth.users (id, email) values ('${A}','a@x.com'), ('${B}','b@x.com')`);

const words = JSON.stringify([
  { english: 'Egg', spanish: 'Huevo', phonetic: 'eg' },
  { english: 'Sun', spanish: 'Sol' },
  { english: ' Lamb ', spanish: ' Cordero ', phonetic: '' },
]);
const save = (u, id, title, w = words) =>
  asUser(u, 'select public.save_vocabulary($1::uuid, $2, $3::jsonb) as id', [id, title, w]);

console.log('\nGuardado');
const created = await save(A, null, '  Pascua  ');
check('crea un vocabulario y devuelve su id', !created.error && /^[0-9a-f-]{36}$/.test(created.rows?.[0]?.id), created.error?.message);
const vocA = created.rows[0].id;

let r = await asUser(A, 'select title, user_id from public.vocabularies');
check('el título se guarda sin espacios sobrantes', r.rows[0]?.title === 'Pascua');
check('user_id se completa con auth.uid()', r.rows[0]?.user_id === A);

r = await asUser(A, 'select position, english, spanish, phonetic from public.vocabulary_words order by position');
check('guarda 3 palabras con posiciones 0,1,2', r.rows.map((x) => x.position).join() === '0,1,2');
check('respeta el orden del arreglo', r.rows.map((x) => x.english).join() === 'Egg,Sun,Lamb');
check('recorta espacios y la fonética vacía queda como ""', r.rows[2].spanish === 'Cordero' && r.rows[1].phonetic === '');

const upd = await save(A, vocA, 'Pascua 2026', JSON.stringify([{ english: 'Bunny', spanish: 'Conejito' }]));
check('actualizar devuelve el mismo id', upd.rows?.[0]?.id === vocA, upd.error?.message);
r = await asUser(A, 'select english, position from public.vocabulary_words');
check('actualizar reemplaza las palabras (no duplica)', r.rows.length === 1 && r.rows[0].english === 'Bunny' && r.rows[0].position === 0);
r = await asUser(A, 'select count(*)::int n, bool_and(updated_at >= created_at) ok from public.vocabularies');
check('hay un solo vocabulario tras actualizar', r.rows[0].n === 1 && r.rows[0].ok === true);

console.log('\nAislamiento entre usuarios (RLS)');
r = await asUser(B, 'select count(*)::int n from public.vocabularies');
check('B no ve los vocabularios de A', r.rows[0].n === 0);
r = await asUser(B, 'select count(*)::int n from public.vocabulary_words');
check('B no ve las palabras de A', r.rows[0].n === 0);
r = await save(B, vocA, 'hackeado');
check('B no puede sobrescribir el vocabulario de A con save_vocabulary (P0002)', r.error?.code === 'P0002', r.error?.message);
r = await asUser(B, `update public.vocabularies set title = 'x' where id = '${vocA}' returning id`);
check('B no puede modificar filas de A (0 filas)', !r.error && r.rows.length === 0);
r = await asUser(B, `delete from public.vocabularies where id = '${vocA}' returning id`);
check('B no puede borrar filas de A (0 filas)', !r.error && r.rows.length === 0);
r = await asUser(B, `insert into public.vocabulary_words (vocabulary_id, position, english, spanish) values ('${vocA}', 5, 'a', 'b')`);
check('B no puede colgar palabras del vocabulario de A (FK compuesta)', r.error?.code === '23503', r.error?.message);
r = await asUser(B, `insert into public.vocabulary_words (vocabulary_id, user_id, position, english, spanish) values ('${vocA}', '${A}', 5, 'a', 'b')`);
check('B no puede insertar fingiendo ser A (RLS WITH CHECK)', r.error?.code === '42501', r.error?.message);
r = await asUser(B, `insert into public.vocabularies (user_id, title) values ('${A}', 'x')`);
check('B no puede crear vocabularios a nombre de A', r.error?.code === '42501', r.error?.message);
r = await asUser(A, 'select count(*)::int n from public.vocabularies');
check('los datos de A siguen intactos', r.rows[0].n === 1);

console.log('\nVisitantes sin sesión');
r = await asAnon('select * from public.vocabularies');
check('anon no puede leer vocabularios', r.error?.code === '42501', r.error?.message);
r = await asAnon('select * from public.vocabulary_words');
check('anon no puede leer palabras', r.error?.code === '42501', r.error?.message);
r = await asAnon(`select public.save_vocabulary(null, 'x', '[]'::jsonb)`);
check('anon no puede ejecutar save_vocabulary', r.error?.code === '42501', r.error?.message);
r = await run('authenticated', '', `select public.save_vocabulary(null, 'x', '[]'::jsonb)`);
check('sin uid válido save_vocabulary falla (28000)', r.error?.code === '28000', r.error?.message);

console.log('\nValidaciones');
r = await save(A, null, 'x'.repeat(121), '[]');
check('título de 121 caracteres rechazado', r.error?.code === '23514', r.error?.message);
r = await save(A, null, 'x'.repeat(120), '[]');
check('título de 120 caracteres aceptado', !r.error, r.error?.message);
r = await save(A, null, null, '[]');
check('título null se guarda como ""', !r.error);
r = await save(A, null, 't', JSON.stringify([{ english: '   ', spanish: 'x' }]));
check('palabra en inglés vacía rechazada', r.error?.code === '23514', r.error?.message);
r = await save(A, null, 't', JSON.stringify([{ english: 'x', spanish: 'y'.repeat(121) }]));
check('traducción de 121 caracteres rechazada', r.error?.code === '23514', r.error?.message);
r = await save(A, null, 't', '{"a":1}');
check('p_words que no es arreglo rechazado (22023)', r.error?.code === '22023', r.error?.message);
r = await save(A, null, 't', JSON.stringify(Array.from({ length: 501 }, (_, i) => ({ english: `e${i}`, spanish: `s${i}` }))));
check('501 palabras rechazadas (54000)', r.error?.code === '54000', r.error?.message);
r = await save(A, null, 't', JSON.stringify(Array.from({ length: 500 }, (_, i) => ({ english: `e${i}`, spanish: `s${i}` }))));
check('500 palabras aceptadas', !r.error, r.error?.message);
r = await asUser(A, `select count(*)::int n from public.vocabularies where title = 't' `);
// Un guardado fallido no debe dejar un vocabulario a medias (la función es atómica por ser una sola sentencia).
check('un guardado fallido no deja filas huérfanas', r.rows[0].n === 1, `n=${r.rows[0].n}`);

console.log('\nLímite de vocabularios por usuario');
await db.exec(`reset role; delete from public.vocabularies where user_id = '${B}'`);
for (let i = 0; i < 100; i++) {
  const x = await save(B, null, `v${i}`, '[]');
  if (x.error) { check(`creación ${i + 1} de 100`, false, x.error.message); break; }
}
r = await asUser(B, 'select count(*)::int n from public.vocabularies');
check('B puede tener 100 vocabularios', r.rows[0].n === 100);
r = await save(B, null, 'uno más', '[]');
check('el vocabulario 101 se rechaza (54000)', r.error?.code === '54000', r.error?.message);

console.log('\nBorrado en cascada');
r = await asUser(A, `delete from public.vocabularies where id = '${vocA}' returning id`);
check('A puede borrar su vocabulario', r.rows.length === 1);
await db.exec('reset role');
r = await db.query(`select count(*)::int n from public.vocabulary_words where vocabulary_id = '${vocA}'`);
check('se borran sus palabras en cascada', r.rows[0].n === 0);
await db.exec(`delete from auth.users where id = '${B}'`);
r = await db.query(`select count(*)::int n from public.vocabularies where user_id = '${B}'`);
check('al borrar un usuario se borran sus vocabularios', r.rows[0].n === 0);

console.log('\nEstructura');
r = await db.query(`select relname, relrowsecurity from pg_class where relname in ('vocabularies','vocabulary_words') order by 1`);
check('RLS activado en ambas tablas', r.rows.length === 2 && r.rows.every((x) => x.relrowsecurity));
r = await db.query(`select count(*)::int n from pg_policies where schemaname='public' and tablename in ('vocabularies','vocabulary_words')`);
check('8 políticas (4 por tabla)', r.rows[0].n === 8, `n=${r.rows[0].n}`);
r = await db.query(`select has_table_privilege('anon','public.vocabularies','select') a, has_table_privilege('authenticated','public.vocabularies','select') b`);
check('anon sin privilegios y authenticated con privilegios', r.rows[0].a === false && r.rows[0].b === true);

// ---------------------------------------------------------------------------
// Planes de aprendizaje y progreso
// ---------------------------------------------------------------------------
console.log('\nPlanes de aprendizaje (catálogo)');
const catalog = JSON.parse(readFileSync(fileURLToPath(new URL('../../assets/plans/catalog.json', import.meta.url)), 'utf8'));
const [C, D] = ['33333333-3333-3333-3333-333333333333', '44444444-4444-4444-4444-444444444444'];
await db.exec(`insert into auth.users (id, email) values ('${C}','c@x.com'), ('${D}','d@x.com')`);

r = await db.query('select id, word_count from public.learning_plans order by position');
check(`la semilla carga los ${catalog.plans.length} planes`, r.rows.length === catalog.plans.length && r.rows.map((x) => x.id).join() === catalog.plans.map((p) => p.id).join());
check('word_count coincide con catalog.json', r.rows.every((x, i) => x.word_count === catalog.plans[i].count));
r = await db.query('select count(*)::int n from public.catalog_words');
check('mismas palabras de catálogo que catalog.json', r.rows[0].n === Object.keys(catalog.words).length, `n=${r.rows[0].n}`);
r = await db.query('select plan_id, count(*)::int n from public.plan_words group by plan_id');
const byPlan = Object.fromEntries(r.rows.map((x) => [x.plan_id, x.n]));
check('plan_words por plan = word_count', catalog.plans.every((p) => byPlan[p.id] === p.count));
r = await db.query('select max(c)::int m from (select count(*) c from public.plan_words group by plan_id, lesson_number) t');
check('ninguna lección pasa de 30 palabras (un cartón)', r.rows[0].m <= 30, `max=${r.rows[0].m}`);
r = await db.query(`select spanish from public.plan_words where plan_id = 'oxford-a1' and word_id = 'house'`);
check('las palabras tienen traducción', r.rows[0]?.spanish?.length > 0, JSON.stringify(r.rows));
r = await db.query(`select count(*)::int n from public.catalog_words where phonetic = ''`);
check('todas las palabras del catálogo tienen fonética', r.rows[0].n === 0, `sin fonética=${r.rows[0].n}`);
r = await db.query(`select id, phonetic from public.catalog_words where id in ('house', 'live-1', 'live-2', 'abolish')`);
const ph = Object.fromEntries(r.rows.map((x) => [x.id, x.phonetic]));
check('la fonética coincide con catalog.json (y distingue live /lɪv/ de live /laɪv/)',
  ['house', 'live-1', 'live-2', 'abolish'].every((k) => ph[k] === catalog.words[k].ph) && ph['live-1'] !== ph['live-2'],
  JSON.stringify(ph));
r = await db.query(`select count(*)::int n from public.catalog_words where icon <> ''`);
const withIcon = Object.values(catalog.words).filter((w) => w.ic).length;
check('los iconos de la base coinciden con catalog.json', r.rows[0].n === withIcon && withIcon > 4500, `n=${r.rows[0].n} json=${withIcon}`);
r = await db.query(`select id, icon, icon_kind from public.catalog_words where id in ('house', 'dog', 'the') order by id`);
const icons = Object.fromEntries(r.rows.map((x) => [x.id, x]));
check('house 🏠 y dog 🐕 tienen icono de la palabra; "the" no tiene',
  icons.house?.icon === '🏠' && icons.house?.icon_kind === 'word' && icons.dog?.icon === '🐕' &&
    icons.the?.icon === '' && icons.the?.icon_kind === null,
  JSON.stringify(icons));
r = await db.query(`select count(*)::int n from public.catalog_words where icon_kind = 'category'`);
check('hay iconos de categoría', r.rows[0].n > 3000, `n=${r.rows[0].n}`);
r = await asUser(C, `update public.catalog_words set icon = 'x' where id = 'house' returning 1`);
check('nadie puede modificar los iconos desde la API', r.error?.code === '42501', r.error?.message);
r = await db.query(`select id from public.learning_plans where id in ('ngsl', 'nawl', 'toeic', 'negocios')`);
check('incluye los planes NGSL, NAWL, TOEIC y BSL', r.rows.length === 4);
r = await asUser(C, `update public.catalog_words set phonetic = 'x' where id = 'house' returning 1`);
check('nadie puede modificar la fonética desde la API', r.error?.code === '42501', r.error?.message);

r = await asAnon('select count(*)::int n from public.learning_plans');
check('anon puede leer los planes (catálogo público)', !r.error && r.rows[0].n === catalog.plans.length, r.error?.message);
r = await asUser(C, 'select count(*)::int n from public.plan_words');
check('un usuario puede leer las palabras de los planes', !r.error && r.rows[0].n > 0, r.error?.message);
r = await asUser(C, `insert into public.learning_plans (id, title, source, position) values ('hack', 'x', 'x', 99)`);
check('nadie puede crear planes desde la API', r.error?.code === '42501', r.error?.message);
r = await asUser(C, `update public.plan_words set spanish = 'x' where word_id = 'house' returning 1`);
check('nadie puede modificar traducciones desde la API', r.error?.code === '42501', r.error?.message);
r = await asAnon(`delete from public.catalog_words where id = 'house'`);
check('anon no puede borrar el catálogo', r.error?.code === '42501', r.error?.message);

console.log('\nPalabras en uso y aprendidas (progreso por plan y usuario)');
const P = 'plan_word_progress';
r = await asUser(C, `insert into public.${P} (plan_id, word_id, status) values
  ('oxford-a1', 'house', 'used'), ('oxford-a1', 'go', 'used'), ('oxford-a1', 'dog', 'learned')`);
check('C agrega 2 palabras a un bingo (en uso) y aprende 1', !r.error, r.error?.message);
r = await asUser(C, `select word_id, status, user_id from public.${P} order by word_id`);
check('C ve sus 3 palabras con su user_id', r.rows.length === 3 && r.rows.every((x) => x.user_id === C));
r = await asUser(C, `select count(*)::int n from public.${P} where plan_id = 'ngsl'`);
check('el progreso es por plan: "house" sigue libre en NGSL', r.rows[0].n === 0);
r = await asUser(C, `insert into public.${P} (plan_id, word_id, status) values ('oxford-a1', 'house', 'learned')
  on conflict (user_id, plan_id, word_id) do update set status = excluded.status, updated_at = now()`);
check('upsert: "house" pasa de en uso a aprendida (lo que usa la app)', !r.error, r.error?.message);
r = await asUser(C, `select status from public.${P} where word_id = 'house'`);
check('… y queda una sola fila, aprendida', r.rows.length === 1 && r.rows[0].status === 'learned');
r = await asUser(C, `insert into public.${P} (plan_id, word_id, status) values ('oxford-a1', 'cat', 'olvidada')`);
check('solo se admiten los estados used y learned', r.error?.code === '23514', r.error?.message);
r = await asUser(C, `insert into public.${P} (plan_id, word_id, status) values ('no-existe', 'cat', 'used')`);
check('no se puede usar un plan que no existe (FK)', r.error?.code === '23503', r.error?.message);
r = await asUser(C, `insert into public.${P} (plan_id, word_id, status) values ('oxford-a1', 'no-existe-xyz', 'used')`);
check('no se puede usar una palabra que no está en el catálogo (FK)', r.error?.code === '23503', r.error?.message);
r = await asUser(D, `select count(*)::int n from public.${P}`);
check('D no ve el progreso de C', r.rows[0].n === 0);
r = await asUser(D, `insert into public.${P} (user_id, plan_id, word_id, status) values ('${C}', 'oxford-a1', 'cat', 'learned')`);
check('D no puede marcar palabras a nombre de C', r.error?.code === '42501', r.error?.message);
r = await asUser(D, `update public.${P} set status = 'used' where user_id = '${C}' returning 1`);
check('D no puede cambiar el progreso de C (0 filas)', !r.error && r.rows.length === 0);
r = await asUser(D, `delete from public.${P} where user_id = '${C}' returning 1`);
check('D no puede borrar el progreso de C (0 filas)', !r.error && r.rows.length === 0);
r = await asAnon(`select count(*)::int n from public.${P}`);
check('anon no puede leer progreso', r.error?.code === '42501', r.error?.message);

// Volver a aplicar la semilla v2 (p. ej. al actualizar el catálogo) no borra el progreso.
const seedV2 = migrationFiles.find((f) => f.includes('seed_plans_v2'));
await db.exec('reset role;' + read(seedV2));
r = await db.query(`select count(*)::int n from public.${P} where user_id = '${C}'`);
check('reaplicar la semilla conserva el progreso', r.rows[0].n === 3, `n=${r.rows[0].n}`);
r = await db.query('select count(*)::int n from public.plan_words');
check('… y no duplica las palabras de los planes',
  r.rows[0].n === catalog.plans.reduce((s, p) => s + p.count, 0), `n=${r.rows[0].n}`);

r = await asUser(C, 'select plan_id, used, learned, total from public.plan_progress()');
const prog = Object.fromEntries((r.rows ?? []).map((x) => [x.plan_id, x]));
check('plan_progress devuelve todos los planes', r.rows?.length === catalog.plans.length, r.error?.message);
check('plan_progress cuenta en uso y aprendidas solo en su plan',
  prog['oxford-a1']?.used === 1 && prog['oxford-a1']?.learned === 2 &&
    catalog.plans.filter((p) => p.id !== 'oxford-a1').every((p) => prog[p.id].used === 0 && prog[p.id].learned === 0),
  JSON.stringify(prog['oxford-a1']));
r = await asUser(D, 'select sum(learned + used)::int s from public.plan_progress()');
check('el progreso de D es 0', r.rows?.[0]?.s === 0, r.error?.message);
r = await asAnon('select * from public.plan_progress()');
check('anon no puede pedir progreso', r.error?.code === '42501', r.error?.message);

r = await asUser(C, `delete from public.${P} where word_id = 'go' returning 1`);
check('C puede liberar una palabra (quitarla de la grilla)', r.rows?.length === 1, r.error?.message);
await db.exec(`reset role; delete from auth.users where id = '${C}'`);
r = await db.query(`select count(*)::int n from public.${P} where user_id = '${C}'`);
check('al borrar un usuario se borra su progreso', r.rows[0].n === 0);
r = await db.query(`select relname from pg_class where relname in ('learning_plans','plan_lessons','catalog_words','plan_words','plan_word_progress') and relrowsecurity`);
check('RLS activado en las 5 tablas de planes', r.rows.length === 5);

console.log('\nOrigen de las palabras de un bingo');
r = await save(A, null, 'Desde un plan', JSON.stringify([
  { english: 'house', spanish: 'casa', phonetic: '/haʊs/', source: 'oxford-a1|house' },
  { english: 'Egg', spanish: 'Huevo' },
]));
r = await asUser(A, `select english, source from public.vocabulary_words where vocabulary_id = $1 order by position`, [r.rows[0].id]);
check('save_vocabulary guarda el origen (plan|palabra) y vacío para las escritas a mano',
  r.rows.length === 2 && r.rows[0].source === 'oxford-a1|house' && r.rows[1].source === '', JSON.stringify(r.rows));

console.log(`\n${passed} correctas, ${failed} fallidas`);
process.exit(failed ? 1 : 0);
