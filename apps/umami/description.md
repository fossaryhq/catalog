Umami is a privacy-friendly web analytics platform. A small tracker script on your websites sends page views and events to your own server; there are no cookies, no cross-site tracking, and visitor IP addresses are anonymised. The dashboard shows visitors, page views, referrers, countries, devices and browsers, and conversions on goals you define.

Compared with Google Analytics, Umami collects less: no advertising identifiers, no fingerprinting for ads, and no data leaves your server. Compared with larger self-hosted suites such as Matomo, Umami stays deliberately small — one application container and one PostgreSQL database, with a short list of features it does well. If you need A/B testing or a long plugin ecosystem, evaluate those tools instead. Session replays and heatmaps do exist in Umami 3; they record far more about each visit than page views, so turn them on only where that is acceptable.

This recipe runs the official Umami 3.5.1 image with PostgreSQL 16. Allow 1 CPU core and 1 GB RAM minimum (2 GB recommended) including the database, plus disk for collected events — growth depends on your traffic. The reliable deployment level is unsupported: this single-server recipe has no external database, replication, or resource limits.

Password login with optional TOTP two-factor authentication is available upstream and is what this recipe configures; the first login uses the seeded `admin` account and Umami forces a password change. There is no SAML, OIDC single sign-on, or trusted-proxy-header login in this build, and SMTP mail is not configured. Backups are not end-to-end encrypted.

The application is MIT licensed; the deployment recipe is MIT licensed too. This entry is experimental until wider deployment evidence exists.

Sources: [documentation](https://umami.is/docs), [Docker deployment](https://umami.is/docs/install), [release v3.5.1](https://github.com/umami-software/umami/releases/tag/v3.5.1), [licence](https://github.com/umami-software/umami/blob/v3.5.1/LICENSE).

## Security assessment

<!-- coverage:security-assessment -->

The reviewed configuration publishes the dashboard on `127.0.0.1` only, requires APP_SECRET and TWO_FACTOR_ENCRYPTION_KEY without defaults, sets `no-new-privileges`, and keeps the database port private. Public access belongs behind an HTTPS reverse proxy.

The seeded `admin` password (`umami`) is public knowledge: sign in through the SSH tunnel, change it immediately, and only then publish the proxy. APP_SECRET protects sessions and TWO_FACTOR_ENCRYPTION_KEY protects TOTP secrets; losing either breaks logins or enabled two-factor authentication, so keep both with the encrypted backup. Anyone who can write to `.env` owns the instance. Event data itself is pseudonymised (hashed IP and user agent-hash), but referrer URLs and page paths can still reveal sensitive details — treat backups as private. This review is not a security audit.
