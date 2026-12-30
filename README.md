# 🛎️ Front Desk

Front Desk makes an [Internet-in-a-Box](https://internet-in-a-box.org/) (IIAB) feel like one place, not a dozen separate
apps. It works on any Internet-in-a-Box. It was made for [Faya Spot](https://github.com/togetherings-org/faya-spot),
which will include it.

What's done and what's next is in the [issues](https://github.com/togetherings-org/front-desk/issues).

## Its parts

Turn each one on or off:

| Part | What it does | Needs |
|---|---|---|
| **Home page** | The box's name and logo, its apps in groups, and a search across all of them | Nothing else |
| **Menu** | A small toolbar on every page: a way home, the apps, who is signed in, and light or dark | Nothing else. With Kolibri, it shows who is signed in |
| **Sign in with Kolibri** | One account for Kolibri, Calibre-Web, and Nextcloud | Kolibri. It turns on Menu, which signs people out of every app when they leave Kolibri |
| **Admin passwords** | A password of its own for each app's admin, in place of the ones IIAB publishes, and a page to see them | IIAB's Admin Console |

- **Sign in with Kolibri and Admin passwords change how people sign in,** so the installer asks before it turns them on.
- **Calibre-Web needs [our version](https://github.com/togetherings-org/calibre-web)** to sign in with Kolibri. IIAB's
  has no way to.
- **Calibre-Web can have another address.** Set `calibreweb_url1: /library` in `/etc/iiab/local_vars.yml` and run IIAB's
  Calibre-Web role, then Front Desk. `/library` is then the whole library, and `/books`, `/videos`, and `/audio` are its
  pages.
- **Nextcloud needs the internet the first time,** to add two of its own apps.

Planned: adding learners from a class list, tools for coaches, and a page for each person.

## Install it

On a box where IIAB's installer has finished:

```sh
git clone https://github.com/togetherings-org/front-desk
cd front-desk
sudo ./install.sh
```

**To choose the parts and change their settings,** copy [`settings.example.conf`](settings.example.conf) to
`/etc/front-desk/settings.conf`, edit it, and run `sudo ./install.sh` again.

**Run it again after an IIAB update.** It's safe to run at any time: it only changes what's missing or out of date.

**To take it out,** set every part to `no`, and run it once more.

It never edits IIAB's own files, apart from the home page's menu, which IIAB expects admins to change. Turning off Home
page puts that back, unless someone has changed it since.

## For other projects

- **Start from your own settings:** `install.sh --settings FILE`. The box's own settings win.
- **Use your own starting groups** on the home page: `FRONT_DESK_HOME_PAGE_GROUPS`.
- **Add a script to the box's pages:** put a file in `/etc/front-desk/page-scripts/` with one line, such as
  `kiwix-reader /my-app/script.js`, and run `install.sh` again ([`shared/pages.sh`](shared/pages.sh)).

How it's designed is in [`docs/design.md`](docs/design.md).

## License

[MIT](LICENSE). Some of the pictures on the home page are other projects' logos
([whose they are](parts/home-page/icons/README.md)).

---
Made by [Togetherings](https://github.com/togetherings-org). Not made or endorsed by Internet-in-a-Box or Learning
Equality.
