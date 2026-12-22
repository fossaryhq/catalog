Ghost is a self-hosted publishing platform for blogs, newsletters and memberships. It gives writers a visual editor, a public site on their own domain, newsletter sends, member signups and paid subscriptions through Stripe. Content, members and settings stay in your own MySQL database and storage volumes.

It suits independent writers, small editorial teams and organizations that want a newsletter and a public archive under one roof without renting a hosted platform. Compared with WordPress, Ghost is narrower: it focuses on publishing, newsletters and members rather than plugins, e-commerce or page builders. Compared with Substack, you own the domain, theme, member list and database, but you also run the server, backups, mail delivery and upgrades yourself.

This recipe runs the official Ghost 6.85.0 image with MySQL 8.0.46. Allow 1 CPU core and 1 GB RAM minimum (2 GB recommended) for Ghost and the database together, plus disk for posts, images and member data; uploads and backups grow with the publication. The reliable deployment level is unsupported: the recipe runs both services on one host with no external database, replication or resource limits. Ghost Admin is English only; the reader-facing parts built into the site (the sign-up portal, comments, search and member emails) follow the site language, Russian included.

Ghost supports email-based two-factor authentication and staff device verification upstream; this recipe disables device verification by default because SMTP is not configured. There is no SAML, OIDC or trusted-proxy-header login. The administrator creates the first owner account at `/ghost` before the proxy is published. Mail transport is set to `Direct`, which is unreliable for password resets, staff invitations and member sign-in links; configure an SMTP provider before relying on email. Newsletters are a separate path: Ghost sends bulk email only through Mailgun, set up in the email newsletter settings of Ghost Admin, and SMTP cannot replace it. Backups are not end-to-end encrypted.

Ghost is MIT licensed, including the self-hosted Admin, themes and API used here; Ghost(Pro) hosted services are separate paid products and are not part of this recipe. The recipe is MIT licensed too. This entry is experimental until wider deployment evidence exists.

Sources: [documentation](https://docs.ghost.org/), [self-hosting configuration](https://docs.ghost.org/config/), [newsletters and Mailgun](https://docs.ghost.org/faq/mailgun-newsletters), [Docker installation](https://docs.ghost.org/install/docker/), [release v6.85.0](https://github.com/TryGhost/Ghost/releases/tag/v6.85.0), [licence](https://github.com/TryGhost/Ghost/blob/v6.85.0/LICENSE).

## Security assessment

<!-- coverage:security-assessment -->

The reviewed configuration publishes Ghost on `127.0.0.1` only, requires both database passwords without defaults, sets `no-new-privileges`, keeps MySQL private and stores site files in a named volume. Public access belongs behind an HTTPS reverse proxy that forwards `X-Forwarded-Proto`, `X-Forwarded-Host` and `X-Forwarded-For`.

Anyone who reaches `/ghost` before setup is complete can create the owner account and take over the instance, so finish setup through an SSH tunnel before opening the proxy. Device verification is off by default so the owner can sign in without mail; enable it after configuring SMTP and consider email 2FA. Anyone who can write `.env` owns the database passwords. Direct mail transport is often blocked and can leave password resets undelivered. Content, members and uploaded files live unencrypted in the volumes and archives, and backups include `.env`; treat them as private data. This review is not a security audit.
