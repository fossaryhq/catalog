import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { compareVersions, updateManifest } from "./refresh-release-tracking.mjs";

test("identical commit-suffixed releases are current without guessing their order", () => {
  assert.equal(compareVersions("2024.10.22-7ca5933", "v2024.10.22-7ca5933"), 0);
  assert.equal(compareVersions("2024.10.22-7ca5933", "v2024.10.22-abcdef0"), null);
});

test("an older maintenance release preserves the last known recipe release check", async () => {
  const source = await readFile(new URL("../apps/nextcloud/manifest.yaml", import.meta.url), "utf8");
  const result = updateManifest(source, "v33.0.10", "2026-10-25T14:00:00Z");
  assert.equal(result.changed, false);
  assert.equal(result.source, source);
});

test("a new upstream release preserves checks of the unchanged recipe", async () => {
  const manifest = await readFile(new URL("../apps/uptime-kuma/manifest.yaml", import.meta.url), "utf8");
  const source = manifest.replace(
    /^  critical_vulnerabilities:\n[\s\S]*?(?=^  breaking_updates:)/m,
    '  critical_vulnerabilities:\n    status: findings\n    checked_at: "2026-10-09T13:58:51Z"\n    critical_count: 1\n    scanner: trivy\n    ids:\n      - CVE-2026-6653\n',
  );
  assert.match(source, /critical_vulnerabilities:\n    status: findings/);
  const result = updateManifest(source, "v99.0.0", "2026-10-25T14:00:00Z");
  assert.equal(result.changed, true);
  assert.match(result.source, /status: update_available/);
  assert.match(result.source, /latest_version: "99.0.0"/);
  assert.equal(result.source.slice(result.source.indexOf("  critical_vulnerabilities:")), source.slice(source.indexOf("  critical_vulnerabilities:")));
  assert.equal(result.source.split("update_tracking:")[0], source.split("update_tracking:")[0]);
  const repeated = updateManifest(result.source, "v99.0.0", "2026-10-26T14:00:00Z");
  assert.equal(repeated.changed, false);
  assert.equal(repeated.source, result.source);
});

test("the release tag is recorded as GitHub spells it, beside the recipe-style version", async () => {
  const source = await readFile(new URL("../apps/kavita/manifest.yaml", import.meta.url), "utf8");
  const withoutTag = source.replace(/\n    latest_tag: [^\n]+/, "");
  const result = updateManifest(withoutTag, "v99.0.0", "2026-12-22T10:00:00Z");
  assert.equal(result.changed, true);
  assert.match(result.source, /    latest_version: "99\.0\.0"\n    latest_tag: "v99\.0\.0"\n/);
  // A second check replaces the tag line instead of adding another one.
  const next = updateManifest(result.source, "v99.0.1", "2026-12-23T10:00:00Z");
  assert.equal((next.source.match(/latest_tag:/g) ?? []).length, 1);
  assert.match(next.source, /latest_tag: "v99\.0\.1"/);
});

test("a known release without a recorded tag gains one", async () => {
  const source = await readFile(new URL("../apps/wakapi/manifest.yaml", import.meta.url), "utf8");
  const current = /application_version: ([^\n]+)/.exec(source)[1].replace(/['"]/g, "");
  const withoutTag = source.replace(/\n    latest_tag: [^\n]+/, "");
  const result = updateManifest(withoutTag, current, "2026-12-22T10:00:00Z");
  assert.equal(result.changed, true);
  assert.match(result.source, new RegExp(`latest_tag: "${current.replace(/\./g, "\\.")}"`));
});

test("a capital V tag is kept as published, and the version still drops it", async () => {
  // fossary's catalogctl compares latest_tag with latest_version ignoring one
  // leading v or V, the same prefix this script strips; the two must agree.
  const source = await readFile(new URL("../apps/kavita/manifest.yaml", import.meta.url), "utf8");
  const result = updateManifest(source, "V99.0.0", "2026-12-22T10:00:00Z");
  assert.match(result.source, /    latest_version: "99\.0\.0"\n    latest_tag: "V99\.0\.0"\n/);
});
