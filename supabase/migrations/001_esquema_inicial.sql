-- Lo Crisol Restaurant · Base de datos de reservas (Supabase / Postgres)
-- Ejecutar entero en Supabase: SQL Editor → New query → pegar → Run.

-- ---------- Tipos ----------
create type turno_t        as enum ('almuerzo', 'comida', 'cena');
create type estado_reserva as enum ('confirmada', 'asistio', 'cancelada');
create type estado_grupo   as enum ('solicitada', 'presupuestada', 'aceptada', 'confirmada', 'rechazada', 'cancelada');
create type tipo_plato     as enum ('chef', 'temporada');   -- chef = Recomendación del chef Cristian

-- ---------- Platos ----------
create table platos (
  id          uuid primary key default gen_random_uuid(),
  tipo        tipo_plato not null default 'chef',
  nombre      text not null check (char_length(nombre) between 1 and 60),
  descripcion text check (char_length(descripcion) <= 240),
  foto_url    text,
  fecha       date,                       -- null = todos los días
  publicado   boolean not null default true,
  creado_en   timestamptz not null default now()
);

-- ---------- Reservas ----------
create table reservas (
  id              uuid primary key default gen_random_uuid(),
  codigo          text not null unique check (codigo ~ '^[A-Z0-9]{6}$'),
  fecha           date not null,
  turno           turno_t not null,
  hora            time not null,
  comensales      int  not null check (comensales between 1 and 20),
  nombre          text not null check (char_length(nombre) between 1 and 60),
  telefono        text not null check (char_length(telefono) between 6 and 20),
  notas           text check (char_length(notas) <= 200),
  plato_id        uuid references platos(id) on delete set null,
  platos_cantidad int  check (platos_cantidad between 1 and 20),
  estado          estado_reserva not null default 'confirmada',
  creado_en       timestamptz not null default now(),
  -- la cena solo viernes (5) y sábado (6)
  constraint cena_solo_vie_sab check (turno <> 'cena' or extract(dow from fecha) in (5, 6))
);
create index reservas_dia on reservas (fecha, turno);

-- ---------- Comensales sin reserva y turnos cerrados ----------
create table turnos_dia (
  fecha       date    not null,
  turno       turno_t not null,
  sin_reserva int     not null default 0 check (sin_reserva >= 0),
  cerrado     boolean not null default false,
  primary key (fecha, turno)
);

-- ---------- Grupos (10 o más) ----------
create table grupos (
  id            uuid primary key default gen_random_uuid(),
  fecha         date not null,
  turno         turno_t not null,
  hora          time,
  comensales    int  not null check (comensales between 10 and 100),
  tipo_evento   text not null default 'Otro',
  nombre        text not null,
  telefono      text not null,
  notas         text check (char_length(notas) <= 500),
  estado        estado_grupo not null default 'solicitada',
  importe       numeric(10, 2),           -- presupuesto
  detalle       text,
  valido_hasta  date,
  creado_en     timestamptz not null default now()
);

create table mensajes_grupo (
  id         bigint generated always as identity primary key,
  grupo_id   uuid not null references grupos(id) on delete cascade,
  autor      text not null check (autor in ('cliente', 'restaurante')),
  texto      text not null check (char_length(texto) between 1 and 1000),
  creado_en  timestamptz not null default now()
);

-- ---------- Presentación del local (una sola fila) ----------
create table ajustes (
  id        int primary key default 1 check (id = 1),
  nombre    text not null default 'Lo Crisol Restaurant',
  lugar     text default 'Guissona · Lleida',
  telefonos text default '642 02 31 60 • 655 406 392',
  instagram text default 'locrisol.restaurant',
  texto     text,
  logo_url  text
);
insert into ajustes (id) values (1);

-- ---------- Aforo: plazas ocupadas por día y turno ----------
create view ocupacion as
select f.fecha, f.turno,
       coalesce(r.ocupadas, 0) + coalesce(t.sin_reserva, 0) as ocupadas,
       100 - coalesce(r.ocupadas, 0) - coalesce(t.sin_reserva, 0) as libres,
       coalesce(t.cerrado, false) as cerrado
from (select fecha, turno from reservas union select fecha, turno from turnos_dia) f
left join (select fecha, turno, sum(comensales) as ocupadas
           from reservas where estado <> 'cancelada' group by fecha, turno) r using (fecha, turno)
left join turnos_dia t using (fecha, turno);

-- ---------- Seguridad (RLS) ----------
-- Clientes (anon): ven platos publicados, la presentación y la ocupación; pueden crear reservas y solicitudes de grupo.
-- Restaurante (usuarios autenticados): acceso completo.
alter table platos          enable row level security;
alter table reservas        enable row level security;
alter table turnos_dia      enable row level security;
alter table grupos          enable row level security;
alter table mensajes_grupo  enable row level security;
alter table ajustes         enable row level security;

create policy "platos publicados visibles" on platos     for select using (publicado);
create policy "presentacion visible"      on ajustes    for select using (true);
create policy "turnos visibles"           on turnos_dia for select using (true);
create policy "crear reserva"             on reservas   for insert to anon with check (estado = 'confirmada');
create policy "pedir presupuesto"         on grupos     for insert to anon with check (estado = 'solicitada');

create policy "restaurante platos"    on platos         for all to authenticated using (true) with check (true);
create policy "restaurante reservas"  on reservas       for all to authenticated using (true) with check (true);
create policy "restaurante turnos"    on turnos_dia     for all to authenticated using (true) with check (true);
create policy "restaurante grupos"    on grupos         for all to authenticated using (true) with check (true);
create policy "restaurante mensajes"  on mensajes_grupo for all to authenticated using (true) with check (true);
create policy "restaurante ajustes"   on ajustes        for all to authenticated using (true) with check (true);

grant select on ocupacion to anon, authenticated;

-- ---------- Datos de ejemplo ----------
insert into platos (tipo, nombre, descripcion) values
  ('chef',      'Canelones de la casa', 'Recomendación del chef Cristian, con bechamel gratinada.'),
  ('temporada', 'Crema de calabaza',    'Con aceite de avellana y picatostes.');
