-- Lo Crisol · Conexión de la web: acceso del restaurante, funciones para clientes y fotos.

-- ---------- Quién es el restaurante ----------
create table admins (
  email text primary key check (email = lower(email))
);
alter table admins enable row level security;  -- sin políticas: solo se gestiona desde el panel de Supabase

create or replace function es_admin() returns boolean
language sql stable security definer set search_path = public, auth as $$
  select exists (
    select 1 from auth.users u join public.admins a on a.email = lower(u.email)
    where u.id = auth.uid() and u.email_confirmed_at is not null
  );
$$;

-- Las políticas del restaurante pasan a exigir ser admin (no basta con tener cuenta).
drop policy "restaurante platos"   on platos;
drop policy "restaurante reservas" on reservas;
drop policy "restaurante turnos"   on turnos_dia;
drop policy "restaurante grupos"   on grupos;
drop policy "restaurante mensajes" on mensajes_grupo;
drop policy "restaurante ajustes"  on ajustes;
create policy "restaurante platos"   on platos         for all to authenticated using (es_admin()) with check (es_admin());
create policy "restaurante reservas" on reservas       for all to authenticated using (es_admin()) with check (es_admin());
create policy "restaurante turnos"   on turnos_dia     for all to authenticated using (es_admin()) with check (es_admin());
create policy "restaurante grupos"   on grupos         for all to authenticated using (es_admin()) with check (es_admin());
create policy "restaurante mensajes" on mensajes_grupo for all to authenticated using (es_admin()) with check (es_admin());
create policy "restaurante ajustes"  on ajustes        for all to authenticated using (es_admin()) with check (es_admin());

-- Los clientes ya no insertan directamente: lo hacen las funciones de abajo, que comprueban el aforo.
drop policy "crear reserva"     on reservas;
drop policy "pedir presupuesto" on grupos;

-- La vista expondría datos con permisos del dueño; se sustituye por una función que solo da totales.
drop view ocupacion;

alter table grupos add column version int not null default 0;  -- sube con cada presupuesto
alter table grupos add column acepta  int;                      -- versión del presupuesto aceptada

-- ---------- Aforo ----------
create or replace function ocupacion(p_desde date default current_date - 90)
returns table (fecha date, turno turno_t, reservadas int, grupos int, sin_reserva int, cerrado boolean)
language sql stable security definer set search_path = public as $$
  with k as (
    select r.fecha, r.turno from reservas r where r.fecha >= p_desde
    union select g.fecha, g.turno from grupos g where g.fecha >= p_desde
    union select t.fecha, t.turno from turnos_dia t where t.fecha >= p_desde
  )
  select k.fecha, k.turno,
    coalesce((select sum(comensales) from reservas r where r.fecha = k.fecha and r.turno = k.turno and r.estado <> 'cancelada'), 0)::int,
    coalesce((select sum(comensales) from grupos g where g.fecha = k.fecha and g.turno = k.turno and g.estado = 'confirmada'), 0)::int,
    coalesce((select t.sin_reserva from turnos_dia t where t.fecha = k.fecha and t.turno = k.turno), 0),
    coalesce((select t.cerrado from turnos_dia t where t.fecha = k.fecha and t.turno = k.turno), false)
  from k;
$$;

create or replace function _usado(p_fecha date, p_turno turno_t) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(reservadas + grupos + sin_reserva, 0) from ocupacion(p_fecha) where fecha = p_fecha and turno = p_turno;
$$;

-- ---------- Reservas de clientes ----------
create or replace function crear_reserva(
  p_codigo text, p_fecha date, p_turno turno_t, p_hora time, p_comensales int,
  p_nombre text, p_telefono text, p_notas text default null,
  p_plato_id uuid default null, p_platos_cantidad int default null
) returns void
language plpgsql security definer set search_path = public as $$
declare v_usado int;
begin
  perform pg_advisory_xact_lock(hashtext(p_fecha::text || p_turno::text));
  if p_fecha < current_date then raise exception 'past'; end if;
  if exists (select 1 from turnos_dia where fecha = p_fecha and turno = p_turno and cerrado) then
    raise exception 'closed';
  end if;
  v_usado := coalesce(_usado(p_fecha, p_turno), 0);
  if v_usado + p_comensales > 100 then
    raise exception 'full' using detail = greatest(0, 100 - v_usado)::text;
  end if;
  if p_plato_id is not null and not exists (select 1 from platos where id = p_plato_id and publicado) then
    p_plato_id := null; p_platos_cantidad := null;
  end if;
  insert into reservas (codigo, fecha, turno, hora, comensales, nombre, telefono, notas, plato_id, platos_cantidad)
  values (p_codigo, p_fecha, p_turno, p_hora, p_comensales, p_nombre, p_telefono, nullif(p_notas, ''), p_plato_id, p_platos_cantidad);
end $$;

-- El código de reserva hace de llave: quien lo tiene puede ver y cancelar esa reserva.
create or replace function mis_reservas(p_codigos text[])
returns table (codigo text, fecha date, turno turno_t, hora time, comensales int, nombre text, telefono text,
               notas text, plato_id uuid, plato_nombre text, platos_cantidad int, estado estado_reserva, creado_en timestamptz)
language sql stable security definer set search_path = public as $$
  select r.codigo, r.fecha, r.turno, r.hora, r.comensales, r.nombre, r.telefono, r.notas,
         r.plato_id, p.nombre, r.platos_cantidad, r.estado, r.creado_en
  from reservas r left join platos p on p.id = r.plato_id
  where r.codigo = any (p_codigos[1:50]);
$$;

create or replace function cancelar_reserva(p_codigo text) returns void
language sql security definer set search_path = public as $$
  update reservas set estado = 'cancelada'
  where codigo = p_codigo and estado = 'confirmada' and fecha >= current_date;
$$;

-- ---------- Grupos de clientes (el id del grupo hace de llave) ----------
create or replace function crear_grupo(
  p_fecha date, p_turno turno_t, p_hora time, p_comensales int, p_tipo text,
  p_nombre text, p_telefono text, p_notas text default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if p_fecha < current_date then raise exception 'past'; end if;
  insert into grupos (fecha, turno, hora, comensales, tipo_evento, nombre, telefono, notas)
  values (p_fecha, p_turno, p_hora, p_comensales, coalesce(nullif(p_tipo, ''), 'Otro'), p_nombre, p_telefono, nullif(p_notas, ''))
  returning id into v_id;
  return v_id;
end $$;

create or replace function mis_grupos(p_ids uuid[]) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(g) || jsonb_build_object('mensajes',
    coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'autor', m.autor, 'texto', m.texto, 'creado_en', m.creado_en) order by m.id)
              from mensajes_grupo m where m.grupo_id = g.id), '[]'::jsonb))), '[]'::jsonb)
  from grupos g where g.id = any (p_ids[1:50]);
$$;

create or replace function grupo_mensaje_cliente(p_id uuid, p_texto text) returns void
language sql security definer set search_path = public as $$
  insert into mensajes_grupo (grupo_id, autor, texto)
  select id, 'cliente', left(p_texto, 1000) from grupos
  where id = p_id and estado not in ('cancelada', 'rechazada');
$$;

create or replace function grupo_aceptar(p_id uuid, p_version int) returns void
language sql security definer set search_path = public as $$
  update grupos set acepta = p_version, estado = 'aceptada'
  where id = p_id and version = p_version and estado = 'presupuestada';
$$;

create or replace function grupo_cancelar_cliente(p_id uuid) returns void
language sql security definer set search_path = public as $$
  update grupos set estado = 'cancelada'
  where id = p_id and estado in ('solicitada', 'presupuestada', 'aceptada', 'confirmada');
$$;

-- ---------- Permisos de las funciones ----------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function es_admin(), ocupacion(date), crear_reserva(text, date, turno_t, time, int, text, text, text, uuid, int),
  mis_reservas(text[]), cancelar_reserva(text), crear_grupo(date, turno_t, time, int, text, text, text, text),
  mis_grupos(uuid[]), grupo_mensaje_cliente(uuid, text), grupo_aceptar(uuid, int), grupo_cancelar_cliente(uuid)
  to anon, authenticated;

-- ---------- Fotos (platos y logotipo) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "restaurante sube fotos"    on storage.objects for insert to authenticated with check (bucket_id = 'fotos' and public.es_admin());
create policy "restaurante cambia fotos"  on storage.objects for update to authenticated using (bucket_id = 'fotos' and public.es_admin());
create policy "restaurante borra fotos"   on storage.objects for delete to authenticated using (bucket_id = 'fotos' and public.es_admin());
