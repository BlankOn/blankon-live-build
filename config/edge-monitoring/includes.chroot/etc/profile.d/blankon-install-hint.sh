# Live system only; blankon-install removes this file from the installed
# system.
#
# On tty1 the installer starts by itself once per boot (right after the
# automatic login). Exiting it leaves you in this shell; run
# "sudo blankon-install" to start it again. Boot with "blankon-noinstall"
# on the kernel command line to get the shell straight away.
if [ -d /run/live/medium ] && [ -t 1 ]; then
	if [ "$(tty)" = /dev/tty1 ] && [ "$(id -u)" != 0 ] \
		&& [ ! -e /tmp/.blankon-install-autostarted ] \
		&& ! grep -qw blankon-noinstall /proc/cmdline; then
		: > /tmp/.blankon-install-autostarted
		sudo blankon-install
	else
		printf '\nThis is the BlankOn Edge live system. To install it, run:\n  sudo blankon-install\n\n'
	fi
fi
