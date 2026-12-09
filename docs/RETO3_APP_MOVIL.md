# Reto 3 · App móvil de RutaLibre en Flutter

**Materia:** Integración de Sistemas · PUCE, 6.º semestre  
**Autor:** Daniel González

| Entregable | Enlace |
| :--- | :--- |
| APK (Android) | [Descargar desde Drive](https://drive.google.com/file/d/1pxQBfyb_o1BL2PZbbWtDhkCyCM5Zrg9v/view?usp=sharing) |
| Código de la app | [`mobile_flutter/`](../mobile_flutter/) |
| Diagramas de migración y arquitectura | [ARQUITECTURA_APP_MOVIL.md](ARQUITECTURA_APP_MOVIL.md) |
| Rutas, pantallas y cómo compilar | [mobile_flutter/README.md](../mobile_flutter/README.md) |
| API desplegada (API Gateway en Azure) | https://rutalibre-autos-api.azurewebsites.net |

---

## 1. Objetivo

En los Retos 1 y 2 se construyó RutaLibre Autos, un marketplace de arrendamiento de autos: backend NestJS en microservicios (ms-identidad, ms-reservas, etc.) detrás de un API Gateway en Azure App Service, y una web en React 19 + Vite. El Reto 3 pide **migrar el marketplace a una app móvil**.

La app ([`mobile_flutter/`](../mobile_flutter/), Flutter 3.50 / Dart 3.14) es **solo un cliente HTTP** de la API ya desplegada. No se modificó el backend, los contratos, el `.env`, los Dockerfiles ni los scripts de despliegue. El negocio (precios, disponibilidad, reglas SRI, cancelación) sigue en el backend; lo que se migró es la **experiencia del cliente**, pantalla por pantalla.

Principios:

- **Sin carrito:** cada reserva es individual y se confirma con una sola petición con `Idempotency-Key`.
- **Sin datos inventados:** lo que la API no informa se muestra como "no disponible".
- **Sin pantallas de administración:** el panel sigue en la web.
- **Sin secretos en el APK:** el cliente inicia sesión y la app envía **su** JWT.

Se usa la API `/api` (la misma de la web) y no `/api/v3`, porque en v3 las reservas exigen la API Key privada de Booking, que no puede ir dentro de un APK.

## 2. Alcance: qué se migró y qué no

| Web (React) | App (Flutter) |
| :--- | :--- |
| SearchForm + ResultsPage | [CatalogoScreen](../mobile_flutter/lib/screens/catalogo_screen.dart) + filtro |
| VehicleDetailPage | [DetalleScreen](../mobile_flutter/lib/screens/detalle_screen.dart) |
| CheckoutPage (extras, SRI) | [CheckoutScreen](../mobile_flutter/lib/screens/checkout_screen.dart) |
| PaymentDialog (RutaPay) | [PagoScreen](../mobile_flutter/lib/screens/pago_screen.dart) |
| VoucherPage | [VoucherScreen](../mobile_flutter/lib/screens/voucher_screen.dart) (QR) |
| MyReservations + Detail | [MisReservas](../mobile_flutter/lib/screens/mis_reservas_screen.dart) + [ReservaDetalle](../mobile_flutter/lib/screens/reserva_detalle_screen.dart) |
| LoginPage + RegisterPage | [LoginScreen](../mobile_flutter/lib/screens/login_screen.dart) (login y registro) |

**No se migró:** el panel de administración, las facturas y la modificación de reservas. La guía pide navegación mínima y prohíbe administración en el móvil; además, un operador de la agencia trabaja en computadora, no en el celular del cliente.

Navegación: **Catálogo → Detalle → (sesión) → Checkout → Pago → Voucher**, y **Mis reservas** en la barra.

## 3. Arquitectura

Los cuatro diagramas (migración, capas, secuencia de una reserva y sondeo) están en **[ARQUITECTURA_APP_MOVIL.md](ARQUITECTURA_APP_MOVIL.md)**.

Arquitectura por capas; cada capa solo conoce a la de abajo y **las pantallas nunca arman URLs ni leen JSON**:

| Capa | Código | Responsabilidad |
| :--- | :--- | :--- |
| Arranque | [`main.dart`](../mobile_flutter/lib/main.dart) | Carga la sesión e inyecta `Sesion` + `ApiService` con `MultiProvider` |
| Configuración | [`config/api_config.dart`](../mobile_flutter/lib/config/api_config.dart) | URL de la API al compilar (`--dart-define`), por defecto el gateway de Azure; timeouts de 20 s y 45 s |
| Pantallas | [`screens/`](../mobile_flutter/lib/screens/) | Las 8 pantallas del cliente |
| Widgets | [`widgets/`](../mobile_flutter/lib/widgets/) | 4 estados de cada vista (cargando, error con Reintentar, vacío, datos), tarjeta de oferta, filtro, imagen, mixin `Sondeo` |
| Servicios | [`services/`](../mobile_flutter/lib/services/) | `ApiService` (HTTP, `Authorization: Bearer`, `X-Correlation-Id`, `Idempotency-Key`, errores RFC 7807), `Sesion` (JWT), `PagoSimulado`, `Validar` (SRI), `Fechas` |
| Modelos | [`models/`](../mobile_flutter/lib/models/) | Lectura tolerante del JSON, sin inventar valores |

### Equivalencias tecnológicas

| Pieza | Web (React) | App (Flutter) |
| :--- | :--- | :--- |
| Navegación | `react-router-dom` | `Navigator` con `MaterialPageRoute` |
| Datos vivos | React Query (refresco 5 s) | `Timer` de 12 s + contador de época |
| Sesión | Contexto + `sessionStorage` | `Provider` + `shared_preferences` (se descarta al vencer el JWT) |
| HTTP | `fetch` | paquete `http` (`ApiService`) |
| Estilos | Tailwind + lucide-react | `ThemeData` Material 3 |
| Fechas y moneda | `Intl` del navegador | paquete `intl` (es-EC, UTC−5) |
| UUID de idempotencia | `crypto.randomUUID()` | paquete `uuid` (v4) |
| Validaciones cédula/RUC | `validation.ts`, `sri.ts` | `validaciones.dart` (misma lógica portada) |
| Pasarela simulada | `tokenizeCard` | `PagoSimulado.tokenizar` (Luhn, marca, CVV) |
| QR del voucher | página del voucher | `qr_flutter` con la URL firmada de la API |
| Fotos | `/cars/*.jpg` de la web | las mismas 10 fotos en `assets/cars` |

Dependencias: `http`, `provider`, `intl`, `qr_flutter`, `uuid`, `shared_preferences`.

## 4. Integración con la API

Todas las llamadas pasan por el API Gateway `https://rutalibre-autos-api.azurewebsites.net`. Implementadas en [`api_service.dart`](../mobile_flutter/lib/services/api_service.dart).

| Función | Ruta | Auth | Respuesta |
| :--- | :--- | :--- | :--- |
| Iniciar sesión | `POST /api/auth/login` | — | `{ accessToken, user }` |
| Crear cuenta | `POST /api/auth/register` | — | `{ accessToken, user }` |
| Ciudades y agencias | `GET /api/locations` | — | lista de ciudades con agencias |
| Catálogo del periodo | `POST /api/search` | — | `{ searchToken, expiresAt, offers[] }` |
| Detalle de un auto | `GET /api/vehicles/{id}` | — | objeto |
| Extras | `GET /api/extras` | — | lista |
| Bloquear el auto (15 min) | `POST /api/checkout/hold` | JWT | `{ holdId, expiresAt }` |
| Precio congelado | `POST /api/checkout/preview` | JWT | `{ orderPreviewId, price }` |
| **Crear reserva** | `POST /api/checkout/confirm` | JWT + `Idempotency-Key` | reserva con `locator` y `voucherPath` |
| Mis reservas | `GET /api/me/reservations[/{id}]` | JWT | lista / reserva |
| Cancelar | `POST /api/me/reservations/{id}/cancel` | JWT | reserva con reembolso o cargo |
| Voucher (QR) | `GET /api/vouchers/{locator}?t={token}` | token firmado | `{ url, … }` |

`hold` y `preview` **no son un carrito**: preparan una sola reserva (bloquean el auto y congelan el precio). La reserva se crea con un único `confirm`.

## 5. Decisiones técnicas

- **Idempotencia** ([checkout_screen.dart](../mobile_flutter/lib/screens/checkout_screen.dart)): la `Idempotency-Key` (UUID v4) se genera una vez por intento de compra. Si hay timeout o falla la red se **reutiliza** (el reintento devuelve la misma reserva, no cobra dos veces); si el servidor ya respondió con error (p. ej. 402 tarjeta rechazada), el siguiente intento usa una clave **nueva**. El botón de pago ignora el doble toque.
- **Sondeo de 12 s** ([sondeo.dart](../mobile_flutter/lib/widgets/sondeo.dart)): consulta silenciosa cada 12 s con la pantalla visible; se pausa con la app en segundo plano o con otra pantalla encima, refresca al volver y se cancela en `dispose`. Un contador de **época** descarta respuestas viejas. Datos casi en vivo sin gastar datos ni batería.
- **Pago tokenizado** ([pago_simulado.dart](../mobile_flutter/lib/services/pago_simulado.dart)): la tarjeta se valida y tokeniza en el teléfono; al backend solo llega `tok_sim_<marca>_<últimos 4>_<nonce>`. Terminación `0002` = rechazada, `9995` = fondos insuficientes.
- **Factura SRI:** consumidor final solo hasta USD 50; por encima se pide cédula, RUC o pasaporte.
- **Cancelación:** disponible mientras el backend diga `canCancel`; con 24 h o más de anticipación es gratis, con menos se cobra un día (la app avisa antes).
- **Seguridad** ([sesion.dart](../mobile_flutter/lib/services/sesion.dart)): solo se guarda el JWT del usuario. El APK release es solo HTTPS y no depurable; la única URL embebida es la del gateway; no contiene API keys, claves privadas, `DATABASE_URL` ni credenciales. El HTTP a `10.0.2.2` existe únicamente en el manifiesto de debug.

## 6. Pruebas y verificación de entrega

- [x] Solo cliente HTTP: ningún archivo del backend, contratos, `.env`, Dockerfile ni scripts de despliegue cambió.
- [x] Sin carrito, sin mocks en la app, sin pantallas de administración.
- [x] `flutter analyze` sin observaciones y `flutter test` en verde: **26 pruebas** ([`test/`](../mobile_flutter/test/)) del cliente HTTP con servidor falso, modelos, validaciones y widgets.
- [x] APK release (54,7 MB) con permiso `INTERNET`, no depurable y solo HTTPS.
- [x] Sin secretos en el APK.
- [x] Probado de punta a punta contra RutaLibre local en emulador Android (reserva, pago rechazado y aprobado, voucher, cancelación) y el APK release contra Azure (catálogo y detalle).

## 7. Problemas encontrados y soluciones

| Problema | Solución |
| :--- | :--- |
| La ruta del proyecto tiene tilde ("Integración") y Gradle / el compilador AOT no aceptan rutas no ASCII | Compilar montando la carpeta como unidad temporal con `subst R:`; `android.overridePathCheck=true` y `kotlin.incremental=false` |
| Faltaba el NDK de Android | Instalado con `sdkmanager` |
| Las fotos `/cars/*.jpg` daban 404 a través del gateway | Empaquetadas como assets de la app |
| Botones con ancho infinito dentro de un `Row` | `minimumSize` fijo |
| Campos de facturación fuera de pantalla no se validaban | `SingleChildScrollView` y salto al primer error |

## 8. Evidencias

| | |
| :---: | :---: |
| ![Catálogo](../mobile_flutter/docs/capturas/01-catalogo-local.png)<br/>Catálogo | ![Buscador](../mobile_flutter/docs/capturas/02-buscador.png)<br/>Buscador |
| ![Detalle](../mobile_flutter/docs/capturas/03-detalle.png)<br/>Detalle | ![Recargo conductor joven](../mobile_flutter/docs/capturas/04-detalle-recargo-joven.png)<br/>Recargo conductor joven |
| ![Inicio de sesión](../mobile_flutter/docs/capturas/05-inicio-sesion.png)<br/>Inicio de sesión | ![Checkout con extras](../mobile_flutter/docs/capturas/06-checkout-extras.png)<br/>Checkout con extras |
| ![Facturación SRI](../mobile_flutter/docs/capturas/07-checkout-facturacion-sri.png)<br/>Facturación SRI | ![Pasarela RutaPay](../mobile_flutter/docs/capturas/08-pasarela-rutapay.png)<br/>Pasarela RutaPay |
| ![Voucher con QR](../mobile_flutter/docs/capturas/09-voucher-qr.png)<br/>Voucher con QR | ![Mis reservas](../mobile_flutter/docs/capturas/10-mis-reservas.png)<br/>Mis reservas |
| ![Confirmar cancelación](../mobile_flutter/docs/capturas/11-cancelar-confirmacion.png)<br/>Confirmar cancelación | ![Reserva cancelada](../mobile_flutter/docs/capturas/12-reserva-cancelada.png)<br/>Reserva cancelada |
| ![APK release contra Azure: catálogo](../mobile_flutter/docs/capturas/13-release-azure-catalogo.png)<br/>APK release contra Azure: catálogo | ![APK release contra Azure: detalle](../mobile_flutter/docs/capturas/14-release-azure-detalle.png)<br/>APK release contra Azure: detalle |

## 9. Conclusiones

- La migración a móvil se hizo **sin tocar el backend**: la app reutiliza la misma API que la web, así que las reglas de negocio no se duplicaron ni pueden divergir entre canales.
- La arquitectura por capas aísla la integración HTTP en un solo servicio (`ApiService`), lo que deja las pantallas simples y facilita probar el cliente con un servidor falso.
- La `Idempotency-Key` y el sondeo con época resuelven dos problemas propios del móvil: redes inestables (no cobrar dos veces) y datos que cambian mientras el usuario mira la pantalla.
- El APK no lleva secretos del sistema: la seguridad depende del JWT de cada usuario, no de claves embebidas.

## Anexo: enlaces

- Repositorio: https://github.com/DanielGonzalezCeli/Arrendamiento-de-Autos
- APK: https://drive.google.com/file/d/1pxQBfyb_o1BL2PZbbWtDhkCyCM5Zrg9v/view?usp=sharing
- Diagramas: [ARQUITECTURA_APP_MOVIL.md](ARQUITECTURA_APP_MOVIL.md)
- README de la app: [mobile_flutter/README.md](../mobile_flutter/README.md)
- Cliente HTTP: [api_service.dart](../mobile_flutter/lib/services/api_service.dart)
- Checkout e idempotencia: [checkout_screen.dart](../mobile_flutter/lib/screens/checkout_screen.dart)
- Sondeo: [sondeo.dart](../mobile_flutter/lib/widgets/sondeo.dart)
- Pruebas: [test/](../mobile_flutter/test/)
- API en Azure: https://rutalibre-autos-api.azurewebsites.net
