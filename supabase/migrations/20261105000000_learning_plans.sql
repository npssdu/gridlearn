-- GridLearn: planes de aprendizaje (estrategias de vocabulario) y progreso por usuario.
--
--   learning_plans 1 ──< plan_lessons 1 ──< plan_words >── 1 catalog_words
--                                                              │
--   auth.users 1 ──< learned_words >───────────────────────────┘
--
-- * El catálogo (planes, lecciones y palabras) es contenido público de solo
--   lectura: lo cargan las migraciones y nadie lo modifica desde la app.
-- * learned_words guarda qué palabras marcó cada usuario como aprendidas. La
--   marca es por palabra del catálogo, no por plan: si "house" está en dos
--   planes, aprenderla cuenta en los dos.
-- * Los datos se generan con tool/plans/build_plans.py (ver la migración
--   siguiente, 20261105000001_seed_learning_plans.sql).

-- ---------------------------------------------------------------------------
-- Catálogo
-- ---------------------------------------------------------------------------

create table public.learning_plans (
  id          text primary key check (id ~ '^[a-z0-9-]{1,40}$'),
  title       text not null check (char_length(title) between 1 and 120),
  description text not null default '',
  level       text,
  source      text not null,
  position    integer not null,
  word_count  integer not null default 0 check (word_count >= 0)
);

comment on table public.learning_plans is 'Planes de aprendizaje (estrategias de vocabulario) predefinidos.';

create table public.plan_lessons (
  plan_id text not null references public.learning_plans (id) on delete cascade,
  number  integer not null check (number > 0),
  title   text not null check (char_length(title) between 1 and 120),
  primary key (plan_id, number)
);

comment on table public.plan_lessons is 'Lecciones de un plan: hasta 30 palabras (un cartón de bingo).';

create table public.catalog_words (
  id      text primary key check (id ~ '^[a-z0-9-]{1,80}$'),
  english text not null check (char_length(english) between 1 and 120),
  -- Sentido cuando la misma palabra tiene varias entradas: bank (money) / bank (river).
  sense   text
);

comment on table public.catalog_words is 'Palabras del catálogo con una clave estable compartida entre planes.';

create table public.plan_words (
  plan_id        text not null,
  lesson_number  integer not null,
  position       integer not null check (position >= 0),
  word_id        text not null references public.catalog_words (id) on delete cascade,
  spanish        text not null check (char_length(spanish) between 1 and 120),
  part_of_speech text not null default '',
  cefr_level     text check (cefr_level in ('A1', 'A2', 'B1', 'B2', 'C1')),
  primary key (plan_id, lesson_number, position),
  foreign key (plan_id, lesson_number)
    references public.plan_lessons (plan_id, number) on delete cascade
);

comment on table public.plan_words is 'Palabras de cada lección, con su traducción y nivel CEFR.';

create index plan_words_word_idx on public.plan_words (word_id);

-- ---------------------------------------------------------------------------
-- Progreso por usuario
-- ---------------------------------------------------------------------------

create table public.learned_words (
  user_id    uuid not null default auth.uid()
             references auth.users (id) on delete cascade,
  word_id    text not null references public.catalog_words (id) on delete cascade,
  learned_at timestamptz not null default now(),
  primary key (user_id, word_id)
);

comment on table public.learned_words is 'Palabras del catálogo que cada usuario marcó como aprendidas.';

-- ---------------------------------------------------------------------------
-- Seguridad
-- ---------------------------------------------------------------------------

alter table public.learning_plans enable row level security;
alter table public.plan_lessons enable row level security;
alter table public.catalog_words enable row level security;
alter table public.plan_words enable row level security;
alter table public.learned_words enable row level security;

-- Catálogo: lectura para todos (también sin sesión, para mostrar los planes
-- antes de registrarse); nadie puede escribir desde la API.
create policy "learning_plans: lectura pública" on public.learning_plans
  for select to anon, authenticated using (true);
create policy "plan_lessons: lectura pública" on public.plan_lessons
  for select to anon, authenticated using (true);
create policy "catalog_words: lectura pública" on public.catalog_words
  for select to anon, authenticated using (true);
create policy "plan_words: lectura pública" on public.plan_words
  for select to anon, authenticated using (true);

revoke all on public.learning_plans, public.plan_lessons, public.catalog_words, public.plan_words
  from anon, authenticated, public;
grant select on public.learning_plans, public.plan_lessons, public.catalog_words, public.plan_words
  to anon, authenticated;

-- Progreso: cada usuario solo ve, marca y desmarca sus propias palabras.
create policy "learned_words: el dueño lee" on public.learned_words
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "learned_words: el dueño marca" on public.learned_words
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "learned_words: el dueño desmarca" on public.learned_words
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.learned_words from anon, public;
grant select, insert, delete on public.learned_words to authenticated;

-- ---------------------------------------------------------------------------
-- Progreso por plan del usuario con sesión (palabras aprendidas / total).
-- security invoker: las políticas de arriba siguen aplicándose.
-- ---------------------------------------------------------------------------

create function public.plan_progress()
returns table (plan_id text, learned integer, total integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id,
         count(l.word_id)::integer,
         p.word_count
    from public.learning_plans p
    left join public.plan_words pw on pw.plan_id = p.id
    left join public.learned_words l
           on l.word_id = pw.word_id and l.user_id = (select auth.uid())
   group by p.id, p.word_count, p.position
   order by p.position;
$$;

revoke execute on function public.plan_progress() from public, anon;
grant execute on function public.plan_progress() to authenticated;
