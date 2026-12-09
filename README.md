# VillaGym

Sistema de gestión del gimnasio VillaGym. Proyecto final de **Programación Móvil III** (Univalle).

**Equipo:** Bohorquez Suarez Santiago · Bustos Franco David · Condori Quiñonez Sebastián · Mollo Chambi Kevin

| Parte | Tecnología | Carpeta |
|---|---|---|
| Base de datos | SQL Server (`villagym_db`) | `database/` |
| API REST | ASP.NET Core (.NET 10) + Entity Framework Core | `api/VillaGym.Api/` |
| App (web, Android, iOS) | Flutter + Riverpod + go_router | `app/` |

Un solo proyecto de Flutter da dos aplicaciones, según dónde se abra:

- **Web, para el personal** (administrador y recepción): el panel de socios, mensualidades, entradas, personal, finanzas, mantenimiento y avisos.
- **App móvil, para socios y coaches**:
  - **Socio**: su carnet QR, su plan, su progreso y su rutina.
  - **Coach (instructor)**: registra mediciones oficiales y arma las rutinas de los socios.

Cada cuenta entra solo por su lado. Si un socio o coach intenta entrar en la web, o una cuenta de administración o recepción en el celular, la app le indica por dónde debe entrar.

---

## Requisitos

- SQL Server (Express o Developer) con autenticación de Windows, y `sqlcmd` en el PATH.
- SDK de .NET 10.
- Flutter 3.x (para compilar la app) y Python 3 (para servir la versión web).

El servidor de base de datos por defecto es `localhost`. Si usas otro, define la variable `VILLAGYM_SQL` (por ejemplo `localhost\SQLEXPRESS`) antes de ejecutar los scripts.

## Puesta en marcha

1. **Crear la base** (la borra y la crea desde cero con datos de prueba):

   ```bat
   crear_base.bat
   ```

   Si la base ya existe y solo quieres agregar las migraciones nuevas sin perder datos, usa `aplicar_migraciones.bat`.

2. **Iniciar la API** en `http://localhost:5080`. La documentación Swagger queda en `/swagger`.

   ```bat
   iniciar_api.bat
   ```

3. **Abrir la app web** en `http://localhost:8090`. La primera vez se compila sola; para recompilar después de un cambio, usa `iniciar_app_web.bat compilar`.

   ```bat
   iniciar_app_web.bat
   ```

   > La app usa rutas reales (`/login`, `/socio`, `/coach`…). El servidor debe responder `index.html` en esas rutas; si no, da 404 al recargar la página. `app/servir_web.py` ya lo hace, pero un `python -m http.server` común no sirve.

4. **App móvil (Android)**: con un emulador o un celular conectado.

   ```bat
   cd app
   flutter run
   ```

   - En el emulador de Android la app busca la API en `http://10.0.2.2:5080`, que apunta a la PC.
   - En un celular real, compila con la IP de la PC en la red local y abre el puerto 5080 en el firewall de Windows:

     ```bat
     flutter run --dart-define=API_URL=http://192.168.1.50:5080
     ```

## Cuentas de prueba

| Tipo | Usuario | Contraseña | Qué muestra |
|---|---|---|---|
| Administrador | `admin` | `Admin123*` | Todo el panel, incluida la sección «App móvil» |
| Recepción | `recepcion` | `Recepcion123*` | Panel de recepción |
| Instructor | `andres` | `Coach123*` | Socios, mediciones y rutinas (app móvil, «Soy coach») |
| Socio al día | `U-0001` (Carla) | `Socio123*` | App completa con progreso, rutina de 3 días y meta |
| Socio por vencer | `U-0012` (Ana Lucía) | `Socio123*` | Aviso de vencimiento |
| Socio en gracia | `U-0007` (Valeria) | `Socio123*` | Plan vencido, pero la app sigue completa durante los días de gracia |
| Socio restringido | `U-0009` (Camila) | `Socio123*` | App restringida: solo carnet, plan e historial |

Dónde entra cada cuenta:

- **Web** (`http://localhost:8090`): solo administración y recepción, con su usuario o correo.
- **App móvil**: se elige **«Soy socio»** (código `U-xxxx` o correo) o **«Soy coach»** (usuario del instructor).

> Las entradas y los pagos no se pueden borrar. Para volver a los datos de prueba originales, ejecuta otra vez `crear_base.bat`.

## La app del socio

| Sección | Contenido |
|---|---|
| Inicio | Estado del plan, entradas de hoy, rutina del día y último peso con su IMC |
| Carnet | Carnet digital con QR (en pantalla completa sube el brillo) y descarga en PDF |
| Progreso | Gráficos de peso, IMC, % de grasa y medidas; metas con avance; historial |
| Rutina | La rutina asignada por día, temporizador de descanso y «día completado»; funciona sin conexión |
| Mi plan | Vencimiento, renovación por WhatsApp, pagos, entradas y precios |
| Tu opinión | Calificar a sus coaches y el buzón de sugerencias (desde el inicio o el menú de la cuenta) |

**Acceso según la mensualidad.** Los días de gracia los configura el administrador en «App móvil» y por defecto son 5.

- **Al día:** más de 7 días para vencer.
- **Por vencer:** de 0 a 7 días.
- **Gracia:** después de vencer, la app sigue completa durante los días de gracia, pero en recepción ya no puede entrar.
- **Restringido:** pasada la gracia, solo quedan carnet, plan e historial; rutinas, metas y nuevas mediciones se bloquean hasta renovar.

**Recordatorios** (Android/iOS): notificaciones locales a las 9:00, tres días y un día antes del vencimiento, el día que vence y durante la gracia.

**Cuentas.** El administrador o recepción activa la app desde la ficha del socio (tarjeta «App del socio»). Se genera una contraseña temporal que se muestra una sola vez, y el socio debe cambiarla al entrar por primera vez.

## Opinión de los socios

Es aparte de «Evaluaciones», que es la evaluación interna del administrador por aspectos.

- **Calificar coaches:**
  - De 1 a 5 estrellas con comentario opcional.
  - Solo puede calificar a los coaches que le asignaron una rutina o lo midieron.
  - Una calificación por coach y por mes, que puede corregir durante ese mes.
  - Exige la app completa.
- **Anonimato:**
  - El coach ve su promedio y los comentarios de meses ya cerrados, sin nombres.
  - El administrador sí ve quién calificó.
  - Una calificación de 1 o 2 estrellas le llega como aviso al administrador.
- **Buzón de sugerencias:**
  - Categorías: instalaciones, máquinas, limpieza, horarios, atención, coaches u otro.
  - Puede enviarse de forma anónima, hasta 3 por día.
  - Está abierto también en modo restringido.
  - Al administrador le llega un aviso; la responde y el socio ve la respuesta en su app.
  - Si es una falla, con «Crear reporte» pasa a **Mantenimiento** ligada a la sugerencia.
- **Panel web («Opinión de socios», solo administrador):**
  - Buzón con filtros.
  - Ranking de coaches por mes: promedio de los socios, mes anterior, histórico y evaluación interna.
  - La ficha del empleado muestra la calificación de los socios junto a la evaluación interna.
  - El reporte mensual tiene la sección «Opinión de los socios».

## La app del instructor

- Busca socios (o solo «mis socios») y ve su progreso y su rutina.
- Registra **mediciones oficiales**. Solo puede borrar las del mismo día, y el socio no puede borrarlas.
- Crea o ajusta rutinas desde el catálogo de ejercicios o reutiliza una anterior. Al asignar una rutina nueva, la anterior se archiva.

El administrador crea las cuentas de instructor desde «App móvil», a partir de cualquier miembro del personal registrado.

## Base de datos

Los scripts de `database/` se ejecutan en orden. Desde el `04` todos se pueden **ejecutar varias veces** sin romper nada (`aplicar_migraciones.bat`) y **no modifican las columnas de las tablas existentes**: solo agregan tablas nuevas. Los scripts `04` y `12` amplían la lista de tipos de aviso permitidos (`chk_notificacion_tipo`).

| Script | Contenido |
|---|---|
| `01` – `03` | Tablas base, consultas, reglas y usuario de la app |
| `04` – `10` | Mensualidades, finanzas, anulaciones, roles, planes, sesiones |
| `11_app_socio.sql` | App del socio: configuración, cuentas de socio e instructor, sesiones, mediciones (IMC calculado), ejercicios, rutinas, días completados y metas |
| `12_opinion_socios.sql` | Calificaciones de los socios a los coaches, buzón de sugerencias, vista `vw_calificacion_coach_mes` y dos tipos de aviso nuevos |

## Seguridad (resumen)

- Contraseñas con PBKDF2-SHA512 (100 000 iteraciones). Tras 5 intentos fallidos la cuenta se bloquea 15 minutos.
- JWT de corta duración más *refresh token* rotativo. Si un refresh ya usado se reutiliza, se cierran todas las sesiones de esa cuenta.
- Cada tipo de cuenta solo accede a lo suyo: un token de socio o de instructor recibe 403 en el panel del personal.
