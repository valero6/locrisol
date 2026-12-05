-- Lo Crisol · Incidencias que anota el restaurante (solo visibles para el restaurante).
create table incidencias (
  id         bigint generated always as identity primary key,
  fecha      date not null,
  turno      turno_t,
  texto      text not null check (char_length(texto) between 1 and 500),
  creado_en  timestamptz not null default now()
);
create index incidencias_fecha on incidencias (fecha);
alter table incidencias enable row level security;
create policy "restaurante incidencias" on incidencias for all to authenticated using (es_admin()) with check (es_admin());
