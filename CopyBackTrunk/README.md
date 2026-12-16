### AUTHOR: Tom Elliott
---

* All this does is copy the files from the trunk web folder to the real document root.
* It can take an argument to tell what path of trunk else it will assume ~/trunk.
* The generated `config.class.php` is not in git. When you pass no `configpath`
  (argument 2 or the `configpath` variable) and the tree's
  `lib/common/functions.sh` defines `writeFogConfig()`, the script generates the
  config with that function, so a deploy cannot lag the installer's template.
  It reads the settings from `fogsettings` (default `/opt/fog/.fogsettings`),
  and keeps the install token from the config that is deployed now. It makes a
  new token only when none is deployed. It prints
  `config: generated from <tree> (writeFogConfig)`.
  * `TFTP_ROOT_DIR`, `SNAPINDIR` and `STORAGE_DATADIR_CAPTURE` are not in
    `.fogsettings`. The script keeps them from the config that is deployed now.
    With no deployed config, they default to `/tftpboot`,
    `<fogprogramdir>/snapins` and `<image share>/dev`.
  * Before it swaps the file in, the script checks it with `php -l`. If a
    constant that the deployed config sets would be empty or not defined, the
    script keeps the deployed config and names the constants.
  * **The generation runs the tree's `lib/common/functions.sh` as root.** Before
    you deploy someone else's branch, read their changes to that file, or name a
    `configpath` to get the copy behavior.
  * An older tree, or a `configpath` you name, gets the old behavior: the script
    copies that file. For an older tree it warns that the copy may lag the
    installer template.
* After deploying it restarts the web server and PHP-FPM (so opcache does not
  keep serving the old code) and every **running** `FOG*` systemd service. The
  daemons load the webroot this script replaces, so without that restart a
  deploy that changes daemon behavior appears to do nothing. Note this
  interrupts an in-flight replication transfer or multicast session, which is
  picked up again on the daemon's next pass — `installfog.sh` has always
  behaved the same way.
