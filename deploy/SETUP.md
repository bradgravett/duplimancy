# Droplet setup (one time)

What the deploy workflow expects before its first run. Run as root on the droplet unless noted.

1. **Docker + compose plugin**
   ```sh
   curl -fsSL https://get.docker.com | sh
   ```
2. **Deploy user** in the `docker` group, owning the app directory
   ```sh
   adduser --disabled-password --gecos "" deploy
   usermod -aG docker deploy
   mkdir -p /srv/duplimancy && chown deploy:deploy /srv/duplimancy
   ```
   Membership in `docker` is effectively root on this box; the key below is the only way in as `deploy`.
3. **CI SSH key** (on your laptop, not the droplet). Use a dedicated key with no passphrase:
   ```sh
   ssh-keygen -t ed25519 -f ~/.ssh/duplimancy_deploy -C "github-actions deploy" -N ""
   ```
   Append `~/.ssh/duplimancy_deploy.pub` to `/home/deploy/.ssh/authorized_keys` on the droplet (dir `700`, file `600`, owned by `deploy`).
4. **GitHub secrets** (repo → Settings → Secrets and variables → Actions):
   - `DEPLOY_HOST`: the droplet's IP
   - `DEPLOY_USER`: `deploy`
   - `DEPLOY_SSH_KEY`: the full contents of `~/.ssh/duplimancy_deploy` (private key)
5. **GHCR pull access.** The image package is private by default. Create a classic PAT with only `read:packages`, then as `deploy`:
   ```sh
   echo <PAT> | docker login ghcr.io -u bradgravett --password-stdin
   ```
   (Or make the package public under GitHub → Packages → duplimancy → Package settings, and skip this.)
6. **Env file** at `/srv/duplimancy/.env`, `chmod 600`, owned by `deploy`. Start from `.env.example`; set at least `POSTGRES_PASSWORD` (`openssl rand -hex 24`) and `WEB_ORIGIN=https://duplimancy.com`, plus the Spaces vars once the bucket exists. `docker-compose.yml` is copied there by every deploy; for a manual first start, `scp docker-compose.yml deploy@<host>:/srv/duplimancy/`.
7. **Caddy** proxies to the container: copy `deploy/Caddyfile` to `/etc/caddy/Caddyfile` (it uses `reverse_proxy 127.0.0.1:3000`), then `systemctl reload caddy`. Porkbun A records for `@` and `www` on both domains should point at the droplet.
8. **Firewall.** Docker-published ports skip ufw. The compose file only binds loopback, but add a DigitalOcean cloud firewall allowing inbound 22, 80, 443 as a backstop.
9. **GC timer**
   ```sh
   cp deploy/duplimancy-gc.service deploy/duplimancy-gc.timer /etc/systemd/system/
   systemctl daemon-reload && systemctl enable --now duplimancy-gc.timer
   ```

Then push to `main` (or run **Deploy** from the Actions tab) and check `curl -s https://duplimancy.com/api/health`.

Postgres data lives in the `duplimancy_pgdata` volume. Back it up with
`docker compose exec -T db pg_dump -U duplimancy duplimancy | gzip > backup.sql.gz`.
