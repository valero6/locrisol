# Lo Crisol Restaurant · Reservas online

Aplicación web de reservas para **Lo Crisol Restaurant** (Guissona, Lleida). Permite a los clientes reservar mesa en segundos desde el móvil, pedir presupuesto para grupos y descubrir las recomendaciones del chef Cristian. El restaurante gestiona todo desde un panel integrado en la misma página.

> **Web en línea: https://valero6.github.io/locrisol/** (GitHub Pages, rama `gh-pages`).
>
> Página única (`index.html`), sin dependencias ni proceso de compilación. Disponible en **castellano** y **català**.

---

## Funcionalidades

### Para los clientes
- **Reserva al momento** por turno: almuerzo (10:00–12:30), comida (13:00–16:00) y cena (20:00–23:00, solo viernes y sábados).
- **Plazas disponibles en tiempo real** por turno y día, con aforo máximo configurable.
- **Código de reserva** para consultar o modificar la reserva.
- **Mis reservas**: listado de las reservas propias y opción de cancelarlas.
- **Grupos y celebraciones** (10 o más comensales): solicitud de presupuesto y conversación directa con el restaurante hasta cerrar el acuerdo.
- **Recomendaciones del chef Cristian** y **platos de temporada**, con foto, que se pueden elegir al reservar.
- **Selector de idioma** Castellano / Català, que se recuerda en cada visita.

### Para el restaurante (panel)
- Vista de reservas por día y turno, con buscador por nombre, teléfono o código.
- Ajuste rápido de comensales y registro de clientes sin reserva.
- Marcar asistencia, cancelar o cerrar turnos a nuevas reservas.
- Gestión de presupuestos de grupos con chat integrado.
- Publicación de platos (foto, descripción, fecha) y resumen de platos pedidos por día.
- **Resumen mensual**: comensales atendidos (con reserva, grupos y sin reserva), reparto por turno, días con más comensales, platos pedidos e incidencias (cancelaciones, reservas sin marcar, grupos rechazados, turnos cerrados, aforo completo y las anotadas por el restaurante). Se puede imprimir.
- Edición de la presentación del local: logotipo, nombre, localidad, teléfonos, Instagram y texto.

## Diseño
- Pensado primero para **móvil**, adaptable a tablet y escritorio.
- Identidad visual de Lo Crisol: **fondo granate y tipografía dorada**, con el anagrama centrado en la cabecera.
- Tipografías *Bricolage Grotesque* e *Instrument Sans* (Google Fonts).
- Accesible: navegación por teclado, etiquetas ARIA y contraste cuidado.

## Tecnología
- HTML, CSS y JavaScript nativos en un solo archivo.
- Sin frameworks ni dependencias de npm.
- Fechas y precios formateados con `Intl` según el idioma (`es-ES` / `ca-ES`).

## Uso

```bash
git clone https://github.com/valero6/locrisol.git
cd locrisol
# Abre index.html en el navegador, o sirve la carpeta:
python3 -m http.server 8000
```

## Base de datos (Supabase)

Las reservas, grupos, platos y la presentación del local se guardan en **Supabase** (proyecto `lo-crisol`, región París). Si Supabase no está disponible, la página pasa a **modo demostración** y guarda los datos solo en el navegador.

- **Clientes**: no ven datos de nadie más. Reservan y consultan a través de funciones del servidor (`crear_reserva`, `mis_reservas`, `crear_grupo`, `mis_grupos`…). El código de reserva y el id del grupo, guardados en su navegador, hacen de llave.
- **Aforo**: `crear_reserva` comprueba en el servidor, con bloqueo, que el turno no esté cerrado ni lleno (100 comensales), así que dos reservas simultáneas no pueden pasarse del límite.
- **Restaurante**: entra desde «Acceso restaurante», al pie de la página, con correo y contraseña. El botón «Panel» solo aparece tras iniciar sesión, y solo los correos de la tabla `admins` (con el correo confirmado) pueden gestionar datos.
- **Fotos**: los platos y el logotipo se suben al bucket público `fotos` de Supabase Storage.

Migraciones en `supabase/migrations/`:

| Archivo | Contenido |
|---|---|
| `001_esquema_inicial.sql` | Tablas, tipos, reglas (cena solo viernes y sábado) y datos de ejemplo |
| `002_web.sql` | Acceso del restaurante, funciones para clientes, aforo atómico y bucket de fotos |
| `003_incidencias.sql` | Incidencias anotadas por el restaurante (solo visibles para él) |

### Dar acceso a una persona del restaurante
1. En Supabase: **Authentication → Users → Add user**, con su correo y una contraseña, marcando *Auto Confirm User*.
2. En **SQL Editor**: `insert into admins (email) values ('correo@ejemplo.com');`

## Configuración
Al principio del script de `index.html`:

| Constante | Descripción | Valor |
|---|---|---|
| `CAP` | Comensales máximos por turno y día | `100` |
| `MAXP` | Comensales máximos por reserva | `20` |
| `GRUPO_MIN` | Mínimo de personas para presupuesto de grupo | `10` |
| `TURNOS` | Turnos, horarios y días de apertura | Almuerzo, comida, cena |

## Contacto
**Lo Crisol Restaurant** · Guissona (Lleida)  
Teléfonos: 642 02 31 60 · 655 406 392  
Instagram: [@locrisol.restaurant](https://www.instagram.com/locrisol.restaurant/)

---

Proyecto desarrollado por **Pablo Valero** ([@valero6](https://github.com/valero6)).
