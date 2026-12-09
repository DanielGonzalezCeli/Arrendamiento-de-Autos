# RutaLibre móvil (Flutter) — Reto 3

App móvil **solo para el cliente final** de RutaLibre Autos. Es únicamente un **cliente HTTP** de la API ya
desplegada en Azure: no modifica el backend, los contratos ni la integración con Booking Central (guía RDA3 §1).

- Sin carrito: cada reserva es individual y se confirma con **una** petición con `Idempotency-Key`.
- Sin datos inventados: lo que no informa la API se muestra como "no disponible".
- Sin consola de administración: el panel sigue en la web.
- Sin secretos en el APK: el cliente inicia sesión y la app envía **su** JWT.

**Entrega del Reto 3 (resumen, APK y evidencias):** [docs/RETO3_APP_MOVIL.md](../docs/RETO3_APP_MOVIL.md)

**Diagramas de la migración y la arquitectura de la app:** [docs/ARQUITECTURA_APP_MOVIL.md](../docs/ARQUITECTURA_APP_MOVIL.md)

## Rutas reales que consume (guía §2.1)

Todas pasan por el **API Gateway** (`https://rutalibre-autos-api.azurewebsites.net`). Se usa la API `/api`
(la misma de la web) y no `/api/v3`, porque en v3 las reservas exigen la API Key privada de Booking, que no
puede ir dentro de un APK (guía §5.2).

| Función en la app | Método + ruta real | Body / query / auth | Respuesta |
| :--- | :--- | :--- | :--- |
| Iniciar sesión | `POST /api/auth/login` | `email`, `password` | `{ accessToken, user }` |
| Crear cuenta | `POST /api/auth/register` | `email`, `password`, `firstName`, `lastName`, `phone?` | `{ accessToken, user }` |
| Ciudades y agencias | `GET /api/locations` | — | `[ { id, name, airports, depots[] } ]` |
| Listar catálogo (disponibilidad del periodo) | `POST /api/search` | `pickupCityId` o `pickupDepotId`, `pickupAt`, `dropoffAt` (RFC 3339, −05:00), `driverAge` | `{ searchToken, expiresAt, offers[] }` |
| Detalle de un auto | `GET /api/vehicles/{id}` | — | objeto |
| Bloquear el auto (15 min) | `POST /api/checkout/hold` | `searchToken`, `vehicleId` · JWT | `{ holdId, expiresAt }` |
| Precio congelado | `POST /api/checkout/preview` | `searchToken`, `vehicleId`, `holdId`, `extras` · JWT | `{ orderPreviewId, price }` |
| **Crear reserva** | `POST /api/checkout/confirm` | `orderPreviewId`, `driver`, `paymentToken`, `billing?` · JWT · `Idempotency-Key` | reserva (`locator`, `voucherPath`…) |
| Listar mis reservas | `GET /api/me/reservations` | JWT | `[ reserva ]` |
| Cancelar reserva | `POST /api/me/reservations/{id}/cancel` | JWT | reserva con `refund` / `cancellationFee` |
| Voucher (QR) | `GET /api/vouchers/{locator}?t={token}` | token firmado de `voucherPath` | `{ url, … }`: `url` es el enlace firmado del QR |

`hold` y `preview` no son un carrito: preparan **una** reserva (bloqueo del auto y precio congelado). La
reserva se crea con un único `POST /api/checkout/confirm`.

## Reglas de negocio que la app refleja (no decide)

- **Pago simulado (RutaPay):** la tarjeta se valida y se tokeniza en el teléfono; al backend solo llega
  `tok_sim_<marca>_<últimos 4>_<nonce>`. Terminación `0002` = rechazada, `9995` = fondos insuficientes.
- **Factura SRI:** consumidor final solo hasta USD 50; por encima se pide cédula, RUC o pasaporte.
- **Cancelación:** disponible mientras el backend diga `canCancel` (hasta el retiro). Con 24 h o más de
  anticipación es gratis; con menos, se cobra un día (la app avisa antes de confirmar).
- **Limpieza de 2 h:** el backend no ofrece un auto para un periodo que choque con sus 2 h de limpieza
  tras una devolución; la app muestra lo que devuelve la búsqueda y no simula el cooldown.

- **Idempotencia:** la `Idempotency-Key` (UUID v4) se genera una vez por intento de compra. Si la red falla o hay
  timeout se reutiliza (reintentar devuelve la misma reserva); si el servidor ya respondió (p. ej. tarjeta
  rechazada) el siguiente intento usa una nueva. El botón de pago ignora el doble toque.

## Pantallas

Navegación mínima: **Catálogo → Detalle → (sesión) → Checkout → Pago → Voucher**, y **Mis reservas** en la barra.

| Pantalla | Qué hace | Ruta(s) |
| :--- | :--- | :--- |
| Catálogo | Ciudad/agencia, fechas, horas y edad; ofertas con foto, precio total y unidades. Pull-to-refresh y sondeo cada 12 s | `GET /api/locations`, `POST /api/search` |
| Detalle | Ficha del auto, periodo, agencias y desglose del precio del backend | `GET /api/vehicles/{id}` |
| Inicio de sesión | Login o registro del cliente (su JWT) | `POST /api/auth/login`, `/register` |
| Checkout | Bloqueo de 15 min con cuenta regresiva, extras con precio en vivo, conductor y factura SRI | `GET /api/extras`, `POST /api/checkout/hold`, `/preview` |
| Pago (RutaPay) | Tarjeta validada y tokenizada en el teléfono; un rechazo (402) permite probar otra | `POST /api/checkout/confirm` |
| Voucher | Código y QR con el enlace firmado real | `GET /api/vouchers/{locator}?t=` |
| Mis reservas | Lista y detalle con estado vivo (sondeo 12 s), voucher y cancelación | `GET /api/me/reservations[/{id}]`, `POST …/cancel` |

Estados en todas las vistas: cargando, error con **Reintentar**, vacío (sin datos inventados) y datos.
Capturas de cada pantalla en [docs/capturas](docs/capturas).

## Ejecutar y compilar

```powershell
cd mobile_flutter
flutter pub get
flutter analyze
flutter test

# Contra RutaLibre local (emulador Android; 10.0.2.2 = el PC). Solo debug permite HTTP a esa IP.
flutter run --dart-define=API_URL=http://10.0.2.2:3000

# APK de entrega (por defecto apunta al gateway en Azure)
flutter build apk --release
```

El APK queda en `build/app/outputs/flutter-apk/app-release.apk`.

**Ruta con tildes (Windows):** la carpeta del proyecto contiene "Integración" y el compilador AOT de release no lee
rutas no ASCII. Se compila montando la carpeta como una unidad temporal (no copia ni mueve nada):

```powershell
subst R: "C:\PUCE\6to Semestre\Integración de sistemas\RETO 1 - ARRENDAMIENTO"
cd R:\mobile_flutter
flutter build apk --release
subst R: /D
```

Por lo mismo `android/gradle.properties` tiene `android.overridePathCheck=true` y `kotlin.incremental=false`.

## Verificación de entrega (guía §6)

- [x] Solo cliente HTTP: ningún archivo del backend, contratos, `.env`, Dockerfile ni scripts de despliegue cambió.
- [x] Sin carrito, sin mocks en la app, sin pantallas de administración.
- [x] `flutter analyze` sin observaciones y `flutter test` en verde (26 pruebas).
- [x] APK release con permiso `INTERNET`, no depurable y sin `networkSecurityConfig` (solo HTTPS); el HTTP a
      `10.0.2.2` existe únicamente en el manifiesto de debug.
- [x] Sin secretos en el APK: la única URL embebida es la del gateway; no contiene API keys, claves privadas,
      `DATABASE_URL` ni credenciales.
- [x] Probado de punta a punta contra RutaLibre local (reserva, pago rechazado y aprobado, voucher, cancelación) y
      el APK release contra Azure en modo lectura (catálogo y detalle).
