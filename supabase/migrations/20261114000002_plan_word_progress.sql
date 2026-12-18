-- GridLearn: progreso por plan con dos estados ("en uso" y "aprendida") y origen
-- de cada palabra de un bingo.
--
-- Antes, learned_words guardaba una marca por palabra compartida entre planes, y el
-- usuario la ponía a mano. Ahora:
--
--   * El usuario elige palabras de UNA lección y las agrega a la grilla: quedan
--     "en uso" (status = 'used') solo en ese plan.
--   * Pasan a "aprendidas" (status = 'learned') cuando las acierta todas en una
--     evaluación con calificación perfecta.
--   * "house" en Oxford A1 y "house" en NGSL son independientes.
--
--   auth.users 1 ──< plan_word_progress >── 1 learning_plans
--                         │
--                         └──────────────── 1 catalog_words
--
-- La clave foránea va a learning_plans y a catalog_words (que la semilla
-- actualiza con upsert), no a plan_words (que la semilla rehace): así,
-- actualizar el catálogo nunca borra el progreso.

create table public.plan_word_progress (
  user_id    uuid not null default auth.uid()
             references auth.users (id) on delete cascade,
  plan_id    text not null references public.learning_plans (id) on delete cascade,
  word_id    text not null references public.catalog_words (id) on delete cascade,
  status     text not null check (status in ('used', 'learned')),
  updated_at timestamptz not null default now(),
  primary key (user_id, plan_id, word_id)
);

comment on table public.plan_word_progress is
  'Palabras de cada plan que el usuario agregó a un bingo (used) o aprendió (learned).';

create index plan_word_progress_learned_idx
  on public.plan_word_progress (user_id, updated_at desc)
  where status = 'learned';

-- Lo aprendido con el esquema anterior se conserva como aprendido en cada plan
-- que incluye la palabra.
insert into public.plan_word_progress (user_id, plan_id, word_id, status, updated_at)
select l.user_id, pw.plan_id, l.word_id, 'learned', l.learned_at
  from public.learned_words l
  join (select distinct plan_id, word_id from public.plan_words) pw using (word_id)
on conflict do nothing;

drop function public.plan_progress();
drop table public.learned_words;

-- ---------------------------------------------------------------------------
-- Seguridad: cada usuario solo ve y cambia su propio progreso.
-- ---------------------------------------------------------------------------

alter table public.plan_word_progress enable row level security;

create policy "plan_word_progress: el dueño lee" on public.plan_word_progress
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "plan_word_progress: el dueño agrega" on public.plan_word_progress
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "plan_word_progress: el dueño cambia" on public.plan_word_progress
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "plan_word_progress: el dueño borra" on public.plan_word_progress
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.plan_word_progress from anon, public;
grant select, insert, update, delete on public.plan_word_progress to authenticated;

-- ---------------------------------------------------------------------------
-- Progreso por plan del usuario con sesión: palabras en uso, aprendidas y total.
-- ---------------------------------------------------------------------------

create function public.plan_progress()
returns table (plan_id text, used integer, learned integer, total integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id,
         count(*) filter (where g.status = 'used')::integer,
         count(*) filter (where g.status = 'learned')::integer,
         p.word_count
    from public.learning_plans p
    left join public.plan_word_progress g
           on g.plan_id = p.id and g.user_id = (select auth.uid())
   group by p.id, p.word_count, p.position
   order by p.position;
$$;

revoke execute on function public.plan_progress() from public, anon;
grant execute on function public.plan_progress() to authenticated;

-- ---------------------------------------------------------------------------
-- Bingos guardados: cada palabra recuerda de qué plan viene ('plan|palabra'),
-- para marcarla como aprendida al evaluar un bingo guardado.
-- ---------------------------------------------------------------------------

alter table public.vocabulary_words
  add column source text not null default '' check (char_length(source) <= 160);

comment on column public.vocabulary_words.source is
  'Origen de la palabra: "plan|clave" si vino de una lección, o vacío si se escribió a mano.';

create or replace function public.save_vocabulary(
  p_id    uuid,
  p_title text,
  p_words jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Se requiere iniciar sesión' using errcode = '28000';
  end if;

  if p_words is null or jsonb_typeof(p_words) <> 'array' then
    raise exception 'p_words debe ser un arreglo JSON' using errcode = '22023';
  end if;

  if jsonb_array_length(p_words) > 500 then
    raise exception 'Un vocabulario admite como máximo 500 palabras' using errcode = '54000';
  end if;

  if p_id is null then
    insert into public.vocabularies (title)
    values (coalesce(btrim(p_title), ''))
    returning id into v_id;
  else
    update public.vocabularies
       set title = coalesce(btrim(p_title), '')
     where id = p_id
    returning id into v_id;

    -- RLS oculta los vocabularios ajenos: no se distingue "no existe" de "no es tuyo".
    if v_id is null then
      raise exception 'Vocabulario no encontrado' using errcode = 'P0002';
    end if;

    delete from public.vocabulary_words where vocabulary_id = v_id;
  end if;

  insert into public.vocabulary_words (vocabulary_id, position, english, spanish, phonetic, source)
  select v_id,
         (t.ord - 1)::integer,
         btrim(t.w ->> 'english'),
         btrim(t.w ->> 'spanish'),
         coalesce(btrim(t.w ->> 'phonetic'), ''),
         coalesce(btrim(t.w ->> 'source'), '')
    from jsonb_array_elements(p_words) with ordinality as t(w, ord);

  return v_id;
end;
$$;

revoke execute on function public.save_vocabulary(uuid, text, jsonb) from public, anon;
grant execute on function public.save_vocabulary(uuid, text, jsonb) to authenticated;
