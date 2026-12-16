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
  * `tftpdirdst` is not in `.fogsettings`: set it in the environment to fill
    `TFTP_ROOT_DIR`. `snapindir` and `storageLocationCapture` default to
    `<fogprogramdir>/snapins` and `<image share>/dev`. These values only matter
    on a first schema install.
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
