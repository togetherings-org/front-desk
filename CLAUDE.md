# Notes for working on this repository

- Front Desk is an add-on for any Internet-in-a-Box (IIAB): a home page, a menu on every page, sign-in with Kolibri, and
  admin passwords. Faya Spot (togetherings-org/faya-spot) installs a release of it. Why it's made this way is in
  `docs/design.md`.
- **It has to work without Faya Spot.** Nothing here may need Faya Spot's files, names, or other steps.
- **Each part has a folder in `parts/`,** and a setting that's `yes` or `no`. A part never reads another part's files or
  settings. What two parts need goes in `shared/`. When a part needs another, `install.sh` turns that on, and says so.
- **Anything that changes how people sign in** starts only when someone says so (`fd_ask` in `install.sh`).
- **Never edit IIAB's own files.** Add ours beside them. The one exception is the home page's menu and tiles, which
  IIAB expects admins to change: they're written only while nobody else has changed them (a fingerprint is kept).
- **Safe to run again:** a second run changes nothing, and turning a part off takes its changes out. Tests check both.
- **Web server files** go through `put_nginx`, `remove_nginx`, and `nginx_apply` (`lib.sh`), which put the old ones back if
  nginx refuses the new ones. Scripts on pages go through `shared/pages.sh`, never a section of a part's own.
- **No passwords in the repository.** The ones a part makes stay on the box.
- Shell scripts run as root on Raspberry Pi OS (Debian 13), with what a stock IIAB has.
- Run `tests/run.sh` (needs nginx, node, php, and Playwright's Chromium), and ShellCheck. GitHub runs the same.
- Then test on the test Pi, in a browser from a computer and a phone. Ask the owner before anything there that deletes
  data or can't be undone.
- Words people see: plain words, sentence case, active voice, and the Oxford comma. Never add a language without asking
  the owner.
- **The issue with the label `status`** has only the version, what's next, and what's done, in under 2,000 characters.
  Everything still to do has its own issue, with the labels in togetherings-org/plans' README. Edit an issue's description
  instead of commenting.
- Every change adds to the CHANGELOG. **The version (`VERSION`) changes only in the first pull request after a release is
  published:** the minor number for a significant update, the patch for a smaller one.
- Changes reach `main` through pull requests only. The owner merges them, and publishes releases (tag `vX.Y.Z`).
