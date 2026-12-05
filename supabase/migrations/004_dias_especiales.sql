-- Lo Crisol · Días especiales. 31/12/2026: solo Gran Cena de Fin de Año (sin almuerzo ni comida).
create or replace function turno_permitido(p_fecha date, p_turno turno_t) returns boolean
language sql immutable set search_path = public as $$
  select case
    when p_fecha = date '2026-12-31' then p_turno = 'cena'
    else p_turno <> 'cena' or extract(dow from p_fecha) in (5, 6)
  end;
$$;

alter table reservas drop constraint cena_solo_vie_sab;
alter table reservas add constraint turno_permitido check (turno_permitido(fecha, turno));
alter table grupos   add constraint turno_permitido check (turno_permitido(fecha, turno));
