# Security Policy

Mac Housekeeper runs with Full Disk Access and ships an optional privileged helper, so security reports are taken seriously.

## Reporting a vulnerability

Please **do not open a public issue**. Report it privately through GitHub's
"Report a vulnerability" button (Security → Advisories) on this repository.

Include what you found, how to reproduce it, and the version you tested. We aim to answer within 7 days.

## Scope

Of particular interest:

- Ways to make the helper (`CleanerHelper`) act on paths or commands outside its allowlist
- Ways for other processes to connect to the helper's XPC service
- Rules or code paths that delete user data unexpectedly
- Update installation that accepts unsigned or wrongly signed downloads
