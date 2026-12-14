# Geografía

Sudamérica: doce países, fichas con banderas y capitales, práctica y desafío
individuales, tablero de progreso por Group. Traslado desde Family Utils sin
importar perfiles, resultados ni intentos anteriores.

24 preguntas: bandera y capital por país; cuatro opciones, sin reloj,
aprobación con 24/24 y reintentos ilimitados. En práctica la respuesta confirmada
no se cambia; la corrección es inmediata. El desafío admite editar respuestas
hasta finalizar y no revela soluciones antes del cierre. Finalizar exige todas
las respuestas guardadas. El repaso crea una práctica nueva con los errores;
una práctica activa impide crear un repaso adicional.

Los tramos de práctica tienen hasta seis preguntas. Se completan al guardar todas.
Se puede saltear y volver; retomar abre la primera pendiente. Dejar para después
no finaliza. Navegar con una elección pendiente pide descartarla explícitamente.
La revisión del desafío permite editar y guardar volviendo a la revisión.
Los conflictos muestran el estado del servidor sin sobrescribir una elección
silenciosamente. Las fichas se consultan mediante panel con Escape y foco restaurado.

## Identidad y autoridad

El jugador y grupo se derivan de `auth.uid()` en la RPC `geography_action`.
Tablas, catálogo y claves en `geography_private`, sin grants para clientes.
La RPC admite progress, family, create, read, answer y finish. Solo family expone
el estado agregado de otros jugadores del mismo grupo. Nunca sus respuestas.
Cada operación de escritura usa UUID, fingerprint, transacción y versión;
los reenvíos no duplican resultados. Una práctica y un desafío activos por jugador.
No necesita Room, host ni Realtime. La sesión actual conserva el acceso; no hay
vinculación entre dispositivos ni recuperación por nombre. El tablero incluye
los Players actuales del Group; no crea perfiles ficticios por cargar la pantalla.

## Recursos y disponibilidad

Recursos estáticos y fuentes conservados en `sources/geografia/` y `public/geografia/`.
Natural Earth: dominio público. flag-icons: MIT. Se conservan las decisiones
cartográficas del origen. Banderas con identificadores opacos y descripciones
accesibles distintas, sin nombre del país. Bolivia pregunta por capital constitucional.

`GEOGRAPHY_ENABLED=true` expone las rutas y tarjeta. La RPC conserva permisos propios.
El service worker existente no almacena intentos ni RPCs. Sin juego offline.

## Publicación y recuperación

Aplicar la nueva migración Supabase y habilitar la variable solo tras autorización
conjunta de publicación. Ocultar la tarjeta/rutas o volver al despliegue anterior
recupera la interfaz sin borrar datos ni revertir migraciones. Family Utils se
retira después de verificar el destino; sus datos históricos permanecen allí.
