Forgejo is a free software Git service for teams and personal projects. It
combines repositories, code review, issues, projects, wikis, releases, and a
package registry without handing source code to an external platform.

This recipe runs the pinned Forgejo 16.0.7 rootless image with PostgreSQL 17.
The web UI and built-in SSH server bind to localhost, and open registration is
disabled. Forgejo Actions and a runner are intentionally out of scope.

### Verify your first repository

Create a private repository after finishing the first-run setup, then push and
clone it over the transport you plan to use. For LAN or remote access, follow
the installation guide's proxy steps and check the advertised clone URL from
a second machine. This Compose recipe excludes Actions runners. Plan and test
your own restore before migrating repositories: restore is not verified for
the current recipe.

### Forgejo 16 is no longer supported

The recipe pins Forgejo 16.0.7. The
[release schedule](https://forgejo.org/releases/) no longer lists the 16 series:
the security releases of 17 and 23 December 2026 came out for 17.0 and 15.0
only. Plan the move to 17.0.5 before you expose the server. 17.0 is supported
until 28 January 2027. The recipe itself does not cover 17 yet.

<!-- coverage:security-assessment -->

### Security and exposure

The full smoke test has passed on amd64; arm64 has not been re-tested for this version; backup and restore remain
untested in practice. Public web access requires an HTTPS reverse proxy. Only
expose SSH after configuring the administrator, keys, and firewall. Repositories,
attachments, and configuration live under `/var/lib/gitea`; PostgreSQL stores
the database separately.
