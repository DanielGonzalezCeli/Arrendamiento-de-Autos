# Arquitectura de la app móvil (Reto 3)

La app [`mobile_flutter/`](../mobile_flutter/) es **solo un cliente HTTP** de la API ya desplegada: no se reescribió el negocio. Precios, disponibilidad, reglas SRI y cancelación siguen viviendo en el backend; lo que se migró a Flutter es la **experiencia del cliente**, pantalla por pantalla.

Contenido:

1. [Qué se migró de la web a la app](#1-qué-se-migró-de-la-web-a-la-app)
2. [Arquitectura interna de la app](#2-arquitectura-interna-de-la-app)
3. [Secuencia de una reserva](#3-secuencia-de-una-reserva-desde-la-app)
4. [Datos vivos: el sondeo de 12 s](#4-datos-vivos-el-sondeo-de-12-s)
5. [Dónde está cada cosa en el código](#5-dónde-está-cada-cosa-en-el-código)

---

## 1. Qué se migró de la web a la app

```mermaid
flowchart LR
  subgraph WEB["Web · Reto 1-2 (React 19 + Vite)"]
    W1["SearchForm + ResultsPage"]
    W2["VehicleDetailPage"]
    W3["CheckoutPage (extras, SRI)"]
    W4["PaymentDialog (RutaPay)"]
    W5["VoucherPage"]
    W6["MyReservations + Detail"]
    W7["LoginPage + RegisterPage"]
    W8["Panel admin · facturas · modificar reserva"]
  end
  subgraph APP["App · Reto 3 (Flutter 3.50 + Dart)"]
    A1["CatalogoScreen + filtro"]
    A2["DetalleScreen"]
    A3["CheckoutScreen"]
    A4["PagoScreen"]
    A5["VoucherScreen (QR)"]
    A6["MisReservas + ReservaDetalle"]
    A7["LoginScreen (login y registro)"]
  end
  W1 --> A1
  W2 --> A2
  W3 --> A3
  W4 --> A4
  W5 --> A5
  W6 --> A6
  W7 --> A7
  W8 -. "se queda en la web" .-x APP
  WEB ==> API[("Misma API /api<br/>API Gateway en Azure<br/>JWT del cliente")]
  APP ==> API
```

**Para explicar:** cada pantalla del cliente en React tiene su equivalente en Flutter y ambos canales consumen la **misma API `/api`** a través del gateway. El panel de administración, las facturas y la modificación de reservas **no se migraron**: la guía pide navegación mínima y prohíbe administración en el móvil, y un operador de la agencia trabaja en computadora, no en el celular del cliente.

| Pieza | Web (React) | App (Flutter) |
| :--- | :--- | :--- |
| Lenguaje y framework | TypeScript · React 19 · Vite | Dart 3.14 · Flutter 3.50 |
| Navegación | `react-router-dom` (URLs) | `Navigator` con `MaterialPageRoute` (pila de pantallas) |
| Datos vivos | React Query, refresco cada 5 s | `Timer` de 12 s (lo pide la guía) + contador de época |
| Sesión | Contexto + `sessionStorage` | `Provider` + `shared_preferences`; se descarta al vencer el JWT |
| Llamadas HTTP | `fetch` (`apiFetch`) | paquete `http` (`ApiService`), timeouts de 20 s y 45 s |
| Estilos | Tailwind CSS · lucide-react | `ThemeData` Material 3 · íconos Material |
| Fechas y moneda | `Intl` del navegador (es-EC) | paquete `intl` |
| UUID de idempotencia | `crypto.randomUUID()` | paquete `uuid` (v4) |
| Validaciones (cédula, RUC) | `validation.ts`, `sri.ts` | `validaciones.dart` (misma lógica, portada) |
| Pasarela simulada | `tokenizeCard` | `PagoSimulado.tokenizar` (Luhn, marca, CVV) |
| QR del voucher | en la página del voucher | `qr_flutter` con la URL firmada que devuelve la API |
| Fotos de los autos | `/cars/*.jpg` de la web | las mismas 10 fotos empaquetadas en `assets/cars` |

---

## 2. Arquitectura interna de la app

```mermaid
flowchart TB
  MAIN["main.dart<br/>carga la sesión · idioma es-EC"]
  CFG["ApiConfig<br/>URL de la API al compilar (--dart-define)"]
  MAIN -- "Provider inyecta Sesion + ApiService" --> UI

  subgraph UI["Presentación"]
    SCR["Pantallas · screens/ (8)<br/>catálogo · detalle · login · checkout<br/>pago · voucher · mis reservas · detalle reserva"]
    WID["Widgets · widgets/<br/>4 estados · tarjeta de oferta · filtro · imagen · Sondeo"]
    SCR --> WID
  end

  subgraph SRV["Servicios · services/"]
    API["ApiService<br/>HTTP, cabeceras, errores"]
    SES["Sesion<br/>JWT del cliente"]
    PAG["PagoSimulado<br/>tokeniza la tarjeta"]
    VAL["Validar (SRI) · Fechas (UTC-5)"]
  end

  MOD["Modelos · models/<br/>Auto · Oferta · DesglosePrecio · ReservaItem · Voucher · Extra"]

  UI --> SRV
  API --> MOD
  CFG --> API
  SES --> PREF[("shared_preferences<br/>solo el JWT")]
  WID --> ASSETS[("assets/cars<br/>10 fotos")]
  API == "HTTPS /api<br/>Bearer JWT + X-Correlation-Id" ==> GW(["API Gateway en Azure"])
```

**Para explicar:** es una arquitectura **por capas** donde cada capa solo conoce a la de abajo. Las pantallas **nunca arman URLs ni leen JSON**: le piden datos a `ApiService`, que pone las cabeceras (`Authorization: Bearer`, `X-Correlation-Id`, `Idempotency-Key`), traduce los errores HTTP a mensajes para el usuario y convierte el JSON con los modelos. La app **no contiene secretos del sistema**: lo único que guarda es el JWT del propio usuario.

| Capa | Archivos | Responsabilidad |
| :--- | :--- | :--- |
| Configuración | [`api_config.dart`](../mobile_flutter/lib/config/api_config.dart) | URL de la API y timeouts |
| Modelos | [`models/`](../mobile_flutter/lib/models/) | Lectura tolerante del JSON, sin inventar valores |
| Servicios | [`services/`](../mobile_flutter/lib/services/) | HTTP, JWT, pasarela simulada, reglas SRI, fechas |
| Pantallas | [`screens/`](../mobile_flutter/lib/screens/) | Las 8 pantallas del cliente |
| Widgets | [`widgets/`](../mobile_flutter/lib/widgets/) | Piezas reutilizables, incluidos los 4 estados de cada vista (cargando, vacío, error, datos) |

---

## 3. Secuencia de una reserva desde la app

```mermaid
sequenceDiagram
  autonumber
  participant App as App Flutter
  participant GW as API Gateway
  participant ID as ms-identidad
  participant RES as ms-reservas

  App->>GW: POST /api/auth/login
  GW->>ID: reenvía
  ID-->>App: 200 accessToken (JWT)

  App->>GW: POST /api/checkout/hold (Bearer)
  GW->>RES: reenvía
  RES-->>App: holdId, el auto queda bloqueado 15 min

  App->>GW: POST /api/checkout/preview (extras)
  GW->>RES: reenvía
  RES-->>App: orderPreviewId, precio congelado

  Note over App: En el teléfono: valida la tarjeta (Luhn, CVV)<br/>y genera tok_sim_visa_4242_... El número nunca sale del dispositivo

  App->>GW: POST /api/checkout/confirm + Idempotency-Key
  GW->>RES: reenvía
  RES-->>App: 201 reserva + voucherPath

  App->>GW: GET /api/vouchers/:pnr?t=...
  GW->>RES: reenvía
  RES-->>App: URL firmada, la app dibuja el QR
```

**Para explicar:** `hold` y `preview` **no son un carrito**: preparan una sola reserva (bloquean el auto y congelan el precio). La reserva se crea con un único `confirm`, que es la **única llamada que cobra** y por eso es la única con `Idempotency-Key`:

- La clave se genera **una vez por intento de compra**.
- Si hay **timeout o falla la red**, se reintenta con **la misma clave**: el servidor reconoce el reintento y no cobra dos veces.
- Si el servidor **sí respondió** con un error (por ejemplo, 402 tarjeta rechazada), se genera **una clave nueva** para el siguiente intento.

---

## 4. Datos vivos: el sondeo de 12 s

```mermaid
stateDiagram-v2
  [*] --> Visible: abre la pantalla
  Visible: Pantalla visible (muestra los últimos datos)
  Consulta: Consulta silenciosa (sin spinner)
  Pausa: Sondeo en pausa
  Cerrada: Pantalla cerrada (dispose cancela el timer)

  Visible --> Consulta: cada 12 s
  Consulta --> Visible: ok, actualiza los datos
  Consulta --> Visible: falla, aviso y conserva los datos
  Visible --> Pausa: minimiza la app u otra pantalla encima
  Pausa --> Visible: vuelve, refresca de inmediato
  Visible --> Cerrada: sale de la pantalla
  Cerrada --> [*]

  note right of Consulta
    Época: cambiar filtros o cancelar sube un contador.
    Una respuesta de una época vieja se descarta.
  end note
```

**Para explicar:** así se cumplen dos reglas de la guía a la vez: **datos casi en vivo** (si otro cliente reserva el último auto, desaparece en máximo 12 s) y **no gastar datos ni batería** cuando nadie mira la pantalla. El contador de **época** evita que una respuesta lenta y vieja pise a una más nueva. El mixin `Sondeo` lo implementa una sola vez y lo reutilizan Mis reservas y el detalle de reserva; el catálogo usa el mismo patrón con su propio timer.

---

## 5. Dónde está cada cosa en el código

| Qué mostrar | Archivo |
| :--- | :--- |
| Cliente HTTP: cabeceras, Bearer, Idempotency-Key, errores | [`services/api_service.dart`](../mobile_flutter/lib/services/api_service.dart) (líneas 80-140) |
| Operaciones de la API (login, buscar, hold, preview, confirmar, reservas, voucher) | [`services/api_service.dart`](../mobile_flutter/lib/services/api_service.dart) (líneas 146-270) |
| Flujo hold → preview → confirm e idempotencia | [`screens/checkout_screen.dart`](../mobile_flutter/lib/screens/checkout_screen.dart) (líneas 72 y 190-200) |
| Regla SRI: consumidor final solo hasta USD 50 | [`screens/checkout_screen.dart`](../mobile_flutter/lib/screens/checkout_screen.dart) (líneas 431-445) |
| Tarjeta tokenizada en el teléfono | [`services/pago_simulado.dart`](../mobile_flutter/lib/services/pago_simulado.dart) |
| Sondeo de 12 s (mixin) | [`widgets/sondeo.dart`](../mobile_flutter/lib/widgets/sondeo.dart) |
| Sondeo y época en el catálogo | [`screens/catalogo_screen.dart`](../mobile_flutter/lib/screens/catalogo_screen.dart) (líneas 46-154) |
| JWT del usuario (sin secretos del sistema) | [`services/sesion.dart`](../mobile_flutter/lib/services/sesion.dart) |
| Inyección con Provider | [`main.dart`](../mobile_flutter/lib/main.dart) |
| QR del voucher | [`screens/voucher_screen.dart`](../mobile_flutter/lib/screens/voucher_screen.dart) |
| Pruebas (26) | [`test/`](../mobile_flutter/test/) |
| Cómo ejecutar y compilar el APK | [`mobile_flutter/README.md`](../mobile_flutter/README.md) |
