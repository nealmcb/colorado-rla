#!/bin/bash
# setup-corla-sprite.sh
# Run this inside a fresh Sprite (Ubuntu 25.x) to get colorado-rla running.
# Takes about 5-10 minutes end to end.
#
# Prerequisites:
#   - A Sprite VM (sprites.dev or sprites.app) with at least 2 GB RAM
#   - sprite-env CLI available (it's pre-installed in all Sprites)
#
# Usage:
#   bash setup-corla-sprite.sh <password>
#
# Example:
#   bash setup-corla-sprite.sh mysecretpassword

set -e

if [ -z "$1" ]; then
    echo "Usage: $0 <password>"
    echo "  The password will be required to log in as any administrator."
    exit 1
fi

REPO_URL="https://github.com/loriinboulder/colorado-rla"
REPO_DIR="$HOME/colorado-rla"
PASSWORD="$1"
PW_HASH=$(echo -n "$PASSWORD" | sha256sum | cut -d' ' -f1)

echo "=== Colorado RLA Sprite Setup ==="
echo "Repo:     $REPO_URL"
echo "Password: $PASSWORD"
echo ""

# ── 1. Install system dependencies ─────────────────────────────────────────
echo "--- Installing Maven and PostgreSQL..."
sudo apt-get update -qq
sudo apt-get install -y maven postgresql 2>&1 | grep -E "Setting up|already"

# ── 2. Clone the repository ─────────────────────────────────────────────────
if [ -d "$REPO_DIR" ]; then
    echo "--- Repo already exists at $REPO_DIR, skipping clone"
else
    echo "--- Cloning repository..."
    git clone "$REPO_URL" "$REPO_DIR"
fi

# ── 3. Patch webpack.config.js ──────────────────────────────────────────────
echo "--- Patching webpack config for remote access..."
WEBPACK="$REPO_DIR/client/webpack.config.js"
# Switch to production API prefix (uses /api/ path, not localhost:8888)
sed -i "s/'DEBUG' : true/'DEBUG' : false/" "$WEBPACK"
# Bind to all interfaces, allow remote hosts, add /api proxy, disable auto-open
python3 - "$WEBPACK" <<'PYEOF'
import re, sys
path = sys.argv[1]
src = open(path).read()
old = """    devServer: {
        static: {
            directory:  path.join(__dirname, '/'),
        },
        host: 'localhost',
        port: 3000,
        open: true,
        // Serve `index.html` on 404.
        historyApiFallback: true,

        // Support HMR on the dev server.
        hot: true,
    },"""
new = """    devServer: {
        static: {
            directory:  path.join(__dirname, '/'),
        },
        host: '0.0.0.0',
        port: 3000,
        open: false,
        allowedHosts: 'all',
        historyApiFallback: true,
        hot: true,
        proxy: [{
            context: ['/api'],
            target: 'http://localhost:8888',
            pathRewrite: { '^/api': '' },
        }],
    },"""
if old in src:
    open(path, 'w').write(src.replace(old, new))
    print("  webpack devServer patched")
elif "'0.0.0.0'" in src:
    print("  webpack already patched, skipping")
else:
    print("  WARNING: could not find expected devServer block — patch it manually")
PYEOF

# ── 4. Patch server JDBC URL (force IPv4) ───────────────────────────────────
echo "--- Patching server JDBC URL to use 127.0.0.1..."
PROPS="$REPO_DIR/server/eclipse-project/src/main/resources/us/freeandfair/corla/default.properties"
sed -i 's|jdbc:postgresql://localhost:|jdbc:postgresql://127.0.0.1:|g' "$PROPS"

# ── 5. Patch DatabaseAuthentication.java (add password checking) ────────────
echo "--- Patching DatabaseAuthentication.java..."
AUTH_FILE="$REPO_DIR/server/eclipse-project/src/main/java/us/freeandfair/corla/auth/DatabaseAuthentication.java"
cat > "$AUTH_FILE" <<'JAVAEOF'
package us.freeandfair.corla.auth;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Random;

import spark.Request;
import spark.Response;

import us.freeandfair.corla.Main;
import us.freeandfair.corla.model.Administrator;
import us.freeandfair.corla.query.AdministratorQueries;

/**
 * Authentication implementation that validates passwords via SHA-256 hash
 * stored in the administrator table's password_hash column.
 */
@SuppressWarnings("PMD.AtLeastOneConstructor")
public final class DatabaseAuthentication extends AbstractAuthentication {
  @Override
  public boolean secondFactorAuthenticate(final Request the_request,
                                          final String the_username,
                                          final String the_second_factor) {
    return true; // second factor not enforced in test mode
  }

  @Override
  @SuppressWarnings({"PMD.ConsecutiveLiteralAppends", "checkstyle:magicnumber"})
  public AuthenticationResult traditionalAuthenticate(final Request the_request,
                                                      final Response the_response,
                                                      final String the_username,
                                                      final String the_password) {
    final Administrator admin = AdministratorQueries.byUsername(the_username);
    final boolean authenticated = admin != null && checkPassword(the_password, admin.passwordHash());
    final Random random = new SecureRandom();
    final StringBuilder sb = new StringBuilder();
    for (int i = 0; i < 3; i++) {
      sb.append('[');
      sb.append(Character.toString((char) ('A' + random.nextInt(9))));
      sb.append(',');
      sb.append(random.nextInt(8) + 1);
      sb.append("] ");
    }
    return new AuthenticationResult(authenticated, sb.toString().trim());
  }

  private boolean checkPassword(final String the_password, final String the_stored_hash) {
    if (the_stored_hash == null || the_stored_hash.isEmpty()) {
      return true; // no hash set: allow any (backward-compat)
    }
    try {
      final MessageDigest digest = MessageDigest.getInstance("SHA-256");
      final byte[] hash = digest.digest(the_password.getBytes(java.nio.charset.StandardCharsets.UTF_8));
      final StringBuilder hex = new StringBuilder();
      for (byte b : hash) {
        hex.append(String.format("%02x", b));
      }
      return hex.toString().equals(the_stored_hash);
    } catch (final NoSuchAlgorithmException e) {
      Main.LOGGER.error("SHA-256 not available", e);
      return false;
    }
  }

  @Override
  public void traditionalDeauthenticate(final Request the_request, final String the_username) {
    the_request.session().removeAttribute(ADMIN);
    the_request.session().removeAttribute(CHALLENGE);
  }

  @Override
  public void twoFactorDeauthenticate(final Request the_request, final String the_username) {
    the_request.session().removeAttribute(ADMIN);
    the_request.session().removeAttribute(CHALLENGE);
  }
}
JAVAEOF

# ── 6. Patch Administrator.java (add password_hash field) ───────────────────
echo "--- Patching Administrator.java..."
ADMIN_FILE="$REPO_DIR/server/eclipse-project/src/main/java/us/freeandfair/corla/model/Administrator.java"
# Add password_hash field after last_logout_time field
python3 - "$ADMIN_FILE" <<'PYEOF'
import sys
path = sys.argv[1]
src = open(path).read()

field = '''
  /**
   * SHA-256 hex hash of the administrator password. Null = any password accepted.
   */
  @Column(name = "password_hash")
  private String my_password_hash;
'''
accessor = '''
  public String passwordHash() {
    return my_password_hash;
  }

'''

marker_field = '  private Instant my_last_logout_time;'
marker_accessor = '  public Instant lastLogoutTime() {'

if 'my_password_hash' in src:
    print("  Administrator.java already patched, skipping")
    sys.exit(0)

src = src.replace(marker_field, marker_field + '\n' + field)
src = src.replace(marker_accessor, accessor + marker_accessor)
open(path, 'w').write(src)
print("  Administrator.java patched")
PYEOF

# ── 7. Build the server JAR ──────────────────────────────────────────────────
echo "--- Building server JAR (this takes a few minutes on first run)..."
cd "$REPO_DIR/server/eclipse-project"
mvn package -DskipTests -q
echo "  JAR built: $(ls -lh target/corla-server-*.jar | awk '{print $5, $9}')"

# ── 8. Install client npm dependencies ──────────────────────────────────────
echo "--- Installing client npm dependencies..."
cd "$REPO_DIR/client"
npm install --silent 2>/dev/null || npm install 2>&1 | tail -3

# ── 9. PostgreSQL setup ──────────────────────────────────────────────────────
echo "--- Setting up PostgreSQL..."
sudo service postgresql start 2>/dev/null || true
sleep 2
sudo -u postgres psql -tc "SELECT 1 FROM pg_roles WHERE rolname='corlaadmin'" | grep -q 1 || \
    sudo -u postgres psql -c "CREATE USER corlaadmin WITH PASSWORD 'corlasecret';"
sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname='corla'" | grep -q 1 || \
    sudo -u postgres psql -c "CREATE DATABASE corla OWNER corlaadmin;"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE corla TO corlaadmin;" 2>/dev/null || true

# ── 10. Sudo permissions for startup script ──────────────────────────────────
echo "--- Configuring sudo for startup script..."
echo "sprite ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/corla-postgres > /dev/null
sudo chmod 440 /etc/sudoers.d/corla-postgres

# ── 11. Write the startup script ─────────────────────────────────────────────
echo "--- Writing startup script..."
cat > "$HOME/start-corla.sh" <<STARTEOF
#!/bin/bash
REPO=$REPO_DIR
JAR=\$REPO/server/eclipse-project/target/corla-server-2.4.7-SNAPSHOT.jar
CREDS=\$REPO/test/corla-test-credentials.psql
LOG=/tmp/corla-server.log
PW_HASH=$PW_HASH

echo "=== Starting colorado-rla ==="

sudo service postgresql start 2>/dev/null || true
sleep 2

sudo -u postgres psql -tc "SELECT 1 FROM pg_roles WHERE rolname='corlaadmin'" | grep -q 1 || \\
    sudo -u postgres psql -c "CREATE USER corlaadmin WITH PASSWORD 'corlasecret';"
sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname='corla'" | grep -q 1 || \\
    sudo -u postgres psql -c "CREATE DATABASE corla OWNER corlaadmin;"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE corla TO corlaadmin;" 2>/dev/null || true

PGPASSWORD=corlasecret psql -U corlaadmin -h 127.0.0.1 -d corla \\
    -c "SELECT 1 FROM administrator LIMIT 1" >/dev/null 2>&1 || {
    echo "Loading test credentials..."
    PGPASSWORD=corlasecret psql -U corlaadmin -h 127.0.0.1 -d corla -f "\$CREDS" || echo "WARNING: credentials load failed"
}

PGPASSWORD=corlasecret psql -U corlaadmin -h 127.0.0.1 -d corla \\
    -c "ALTER TABLE administrator ADD COLUMN IF NOT EXISTS password_hash VARCHAR(64);
        UPDATE administrator SET password_hash = '\${PW_HASH}' WHERE password_hash IS NULL OR password_hash != '\${PW_HASH}';" \\
    2>/dev/null || echo "WARNING: password setup failed"

pkill -f corla-server 2>/dev/null || true
sleep 1

echo "Starting corla server..."
java -jar "\$JAR" > "\$LOG" 2>&1 &
echo "Server PID: \$!"

echo "Waiting for server to initialize..."
for i in \$(seq 1 30); do
    grep -q "Started @" "\$LOG" 2>/dev/null && echo "Server ready!" && break
    sleep 2
done

echo "=== Starting webpack dev server on port 3000 ==="
cd "\$REPO/client"
exec npm start
STARTEOF
chmod +x "$HOME/start-corla.sh"

# ── 12. Register as Sprite service ──────────────────────────────────────────
echo "--- Registering Sprite service..."
sprite-env services delete corla 2>/dev/null || true
sprite-env services create corla \
    --cmd /bin/bash \
    --args "$HOME/start-corla.sh" \
    --http-port 3000 \
    --no-stream

# ── 13. Done ─────────────────────────────────────────────────────────────────
SPRITE_URL=$(sprite-env info 2>/dev/null | python3 -c "import json,sys; print(json.load(sys.stdin).get('sprite_url','(check: sprite-env info)'))" 2>/dev/null || echo "(check: sprite-env info)")

echo ""
echo "=== Setup complete! ==="
echo ""
echo "The server is initializing in the background."
echo "Watch progress: tail -f /.sprite/logs/services/corla.log"
echo ""
echo "Your URL (private by default):"
echo "  $SPRITE_URL"
echo ""
echo "To make it public (anyone with the URL can access):"
echo "  sprite login"
echo "  sprite url update --auth public"
echo ""
echo "Credentials:"
echo "  State admin:        stateadmin1 / $PASSWORD"
echo "  County admin:       countyadmin3 / $PASSWORD  (Arapahoe, county 3)"
echo "  Second factor:      type 'aaa' in each field"
echo ""
echo "Test data files:"
echo "  https://github.com/loriinboulder/colorado-rla/tree/main/test/e-1-20170310104116/"
echo ""
echo "Full walkthrough: see TESTING.md in the cloned repo, or ask Neal."
