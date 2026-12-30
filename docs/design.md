# How Front Desk is designed

## The folders

| Folder | What's in it |
|---|---|
| `parts/` | One folder for each part people can turn on or off |
| `shared/` | What more than one part uses. None of it is a choice |
| `install.sh` | Works out which parts are on, then runs all of them. A part that's off takes its changes out |
| `lib.sh` | Helpers for writing files, restarting services, and checking the web server's settings |

## Why the parts depend on each other

**Sign in with Kolibri needs Menu.** Each app keeps its own sign-in after someone has signed in with Kolibri, and Kolibri
can't end those. The menu can: it's on every page, notices when the person in Kolibri changes, and signs the last one out of
the other apps. Without it, the next person on a shared computer could open the last person's files.

**Learners needing a password is part of it, not a choice of its own.** IIAB sets Kolibri up so learners can sign in with
only a username. Once Kolibri opens other apps too, anyone who knows a learner's username could read their files. The
installer changes this once, and then it's the school's choice in Kolibri.

**Home page and Menu work alone.** Without the menu, the home page follows the device's light or dark theme, and has no
settings. Without our home page, the menu's Home link opens IIAB's.

## Scripts on the box's pages

nginx takes only one section for an address, so two parts can't each add a script to the same page. So each part only
says which script goes on which pages, in a small file in `/etc/front-desk/page-scripts/`, and `shared/pages.sh` writes all
the sections. No part reads another's files or settings, and other projects can add scripts the same way.

## The Kolibri plugin

`front_desk` is a small plugin with no choice of its own: it's there while a part needs it. Its addresses are under
`/kolibri/front-desk/`. They only answer requests with the `X-Front-Desk` header, which a page can send only to its own
server, so other sites can't use them.

## If something goes wrong

**The web server's files are kept until the new ones pass its own check.** If they don't, the old ones go back, so the box
still works after its next restart.

## Names

- **No "Faya" in it,** so others feel free to use it, and no "IIAB", so it doesn't look like one of their own projects.
- **Our files are in folders named `front-desk`,** and our web server files start with `front-desk-`.
- **The service bell** is for this repository, not for the menu's button, where it would look like Nextcloud's
  notifications.
