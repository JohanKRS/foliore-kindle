#!/bin/sh
# Name: Foliore
# Author: Foliore
# Icon: @ICON@
# DontUseFBInk
# The Kindle lists this file as a book (its header lines must stay within the
# first six), and a tap runs it: Foliore's KOReader starts, and the Kindle's
# home comes back when Foliore is left. Output goes nowhere, so the launcher's
# end can never stop it.
exec /mnt/us/foliore/koreader/koreader.sh >/dev/null 2>&1
