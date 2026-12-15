# Papá Noel Secreto 2026 ❤️

Intercambio familiar con un máximo de $50.000 COP. Código estático para GitHub Pages y datos privados en Supabase. Una sola edición por proyecto Supabase (2–100 personas). No contiene nombres ni invitaciones reales.

## Puesta en marcha

1. Crea un proyecto nuevo en https://supabase.com/dashboard. En SQL Editor, ejecuta íntegramente `schema.sql` una sola vez. Si falla, no sigas hasta resolverlo.
2. En Authentication → Users, crea tu usuario administrador con correo y contraseña robusta y confírmalo. Deshabilita el registro público de usuarios. En SQL Editor, ejecuta la siguiente consulta sustituyendo el correo por el de ese usuario:
   ```sql
   insert into santa_private.admins(uid)
   select id from auth.users where email='TU_CORREO';
   ```
   Verifica que se insertó exactamente una fila.
3. En Connect o Settings → API Keys copia la URL del proyecto y la clave **publishable** (o la antigua `anon`). Completa `config.js`:
   ```js
   window.SANTA_CONFIG = { url: "https://TU-PROYECTO.supabase.co", key: "sb_publishable_..." };
   ```
   Nunca uses claves `secret`, `service_role`, contraseña del administrador o contraseña de la base de datos en GitHub. La clave pública no concede acceso directo a las tablas privadas.
4. Crea un repositorio público `papa-noel-secreto` en GitHub (el código puede ser público; los datos no). Sube los archivos de este paquete a la raíz, sin el ZIP. Settings → Pages → Deploy from a branch → `main` → `/ (root)` → Save. La URL de publicación aparece allí cuando termine la compilación.
5. En la URL publicada abre `#admin` (o pulsa Administración). Inicia sesión, pega los nombres definitivos, uno por línea. Los homónimos requieren nombres o apodos diferentes. Confirma la creación una sola vez. Comparte los enlaces individuales desde WhatsApp.
6. Valida antes de compartir con la familia: se recomienda hacer el recorrido con 2 o 3 nombres ficticios en un proyecto Supabase de prueba independiente. Usa ventanas privadas distintas para simular participantes. Comprueba que no se ven destinatarios antes de que todos guarden sus deseos; que cada persona recibe exactamente un destinatario diferente de sí misma; que un enlace inválido falla; y que un usuario no autorizado no accede a administración.

## Comportamiento

- De 1 a 3 deseos distintos sin límite de caracteres impuesto por la aplicación (sujeto a límites técnicos de la plataforma). Se editan hasta que la última persona guarda su carta; luego quedan cerrados.
- Se muestran los nombres de quienes faltan, solo a los participantes con invitación válida. No se muestran sus deseos hasta que corresponda revelar el destinatario.
- El sorteo se realiza automáticamente una vez, en la misma transacción que completa la lista, con una permutación aleatoria sin autoasignaciones. Cada participante recibe un regalo. La asignación queda guardada.
- El administrador puede consultar toda la relación tras el sorteo, el estado de revelación, copiar enlaces y exportar CSV. Para minimizar exposición, el inicio de sesión del administrador no persiste tras recargar la página.
- La invitación funciona como llave privada: quien la tenga podrá actuar como ese participante. No reenviar. Los enlaces llevan la llave en el fragmento URL, no en la ruta. WhatsApp recibe el texto que se comparte. No hay recuperación o revocación de invitaciones desde la interfaz V1. La contraseña de administración se gestiona en Supabase.
- No se valida automáticamente el precio de un regalo; es una regla familiar. No se admiten exclusiones entre parejas en esta V1. No se ofrece reinicio/destrucción desde la interfaz, para evitar perder resultados.
- Para una nueva edición crea un proyecto Supabase independiente y publica otra configuración; no reutilices la base activa sin respaldar y planificar una migración.

## Seguridad y despliegue

Las tablas están en `santa_private` con RLS y sin permisos directos para los clientes. Las tres funciones RPC son deliberadamente limitadas; administración verifica `auth.uid()` contra la lista de administradores. El token individual tiene 244 bits aleatorios aproximados (dos UUID v4). El bloqueo de fila serializa las solicitudes y evita sorteos concurrentes. No hay persistencia de sesión en localStorage. La versión no ha sido auditada para uso público masivo.

Documentación: [GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site), [Supabase funciones](https://supabase.com/docs/guides/database/functions), [Claves API](https://supabase.com/docs/guides/getting-started/api-keys).

### Actualización de una instalación existente
Ejecuta únicamente `actualizar_sin_limite.sql` en SQL Editor y actualiza `app.js`, `index.html`, `schema.sql` y `README.md` en GitHub. No vuelvas a ejecutar `schema.sql` en una instalación existente.
