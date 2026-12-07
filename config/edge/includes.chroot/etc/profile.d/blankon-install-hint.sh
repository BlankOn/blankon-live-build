# Shown on login in the live system only; blankon-install removes this file.
if [ -d /run/live/medium ] && [ -t 1 ]; then
	printf '\nThis is the BlankOn edge live system. To install it, run:\n  sudo blankon-install\n\n'
fi
