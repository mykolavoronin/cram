# Release checks that passed on another Mac

GitHub's Macs have no graphics card, no Retina screen and no permission for notifications. `<version>.txt` names the
checks that can't pass there, tested on a Mac that has them: the tested commit's full id, the day, then a line for each
web feature's scenario (or `snapshots`) with why. `scripts/release-tested.py` takes it for the tested code only: any
change but a text's ends it. Everything else that fails still stops the release. Write a file only after every web
feature and every snapshot passed on that commit, and name a check only when its cause on GitHub is known.
