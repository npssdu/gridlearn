-- GridLearn: fonética de las palabras del catálogo.
--
-- Cada palabra del catálogo guarda su pronunciación en AFI (inglés americano),
-- p. ej. '/əˈbɑlɪʃ/'. Sale del CMU Pronouncing Dictionary (ver tool/plans/phonetics.py)
-- y la carga la migración siguiente, 20261114000001_seed_plans_v2_phonetics.sql, que
-- además añade los planes NGSL, NAWL, TOEIC y BSL.
--
-- La columna tiene valor por defecto: las filas de la semilla anterior siguen siendo
-- válidas hasta que la nueva semilla las actualiza.

alter table public.catalog_words
  add column phonetic text not null default ''
  check (char_length(phonetic) <= 120);

comment on column public.catalog_words.phonetic is
  'Pronunciación en AFI (inglés americano) entre barras, p. ej. /əˈbɑlɪʃ/.';
