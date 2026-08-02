configuration and fixes to make [appt](https://github.com/emacs-mirror/emacs/blob/master/lisp/calendar/appt.el) work reliably with org-mode appointments on android using termux

# prerequisites
- [Termux](https://github.com/termux/termux-app)
- [Termux:API](https://github.com/termux/termux-api)
- [Termux:Boot](https://github.com/termux/termux-boot) (optional)

android app permissions:
- notification permission
- unrestricted battery usage
- background activity enabled (if available)

packages:
- termux-api
- syncthing (for syncing org files with another device)

# starting emacs

start the daemon:
```
emacs --daemon
```
this way you don't need to keep an interactive emacs session open all the time and it works better with termux:boot

to open emacs:
```
emacsclient -nw
```

if you want, you can set a bash alias to open emacs more easily. add it to your `.bashrc`:
```
alias emacs="emacsclient -nw"
```

# Termux:Boot
1. create the boot script:
   ```
   mkdir -p ~/.termux/boot
   ```
2. create a script to start syncthing and emacs:
   ```
   nano ~/.termux/boot/start-services.sh
   ```
   add:
   
   ```
   #!/data/data/com.termux/files/usr/bin/bash

   pgrep syncthing >/dev/null || syncthing >/dev/null 2>&1 &

   pgrep emacs >/dev/null || emacs --daemon >/dev/null 2>&1
   ```

# how to apply
just copy the contents of `appt-fix.el` into your `config.el`
