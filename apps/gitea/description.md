Gitea is an open-source Git service for small teams and personal projects. It
combines repositories, code review, issues, projects, wikis, releases, package
registries, and built-in CI/CD support without handing code to an external
platform.

This recipe runs the pinned official Gitea 28.2.0 image with PostgreSQL 17.11.
The web UI and built-in SSH server bind to localhost, and open registration is
disabled. Gitea Actions and a runner are intentionally out of scope.

### Verify Git access before importing repositories

After the first-run setup, create a private test repository and check that you
can push and clone it using the URL shown in Gitea. If you expose the site
through a reverse proxy, repeat the check from another machine and verify the
SSH port in the advertised clone URL. The Compose recipe uses PostgreSQL and
does not include an Actions runner. The current recipe records a tested restore
on amd64.

<!-- coverage:security-assessment -->

### Security and exposure

The full smoke test has passed on amd64; arm64 has not been re-tested for this version; backup and restore remain
untested in practice. Public web access requires an HTTPS reverse proxy. Only expose
SSH after configuring the administrator, keys, and firewall. Repositories,
attachments, and configuration live under `/data`; PostgreSQL stores the
database separately.
