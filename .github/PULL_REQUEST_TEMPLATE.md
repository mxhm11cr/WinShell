## Problem and resulting behavior

Related issue:
What triggers the problem, and what changes for the user?

## Safety and reversibility

Does this change any macOS preference, login item or file outside
`~/Library/Application Support/WinShell`? If so, how is it backed up and restored?

## Testing evidence

Tested commit:
WinShell version / macOS version / Mac model:
Steps and before/after results:
On → off check (`winshell status` after disable):
Screenshots or video (reviewed for personal data):

If not tested on a real Mac, keep this PR as **Draft** and list what remains.

## Readiness

- [ ] I read CONTRIBUTING.md and described the testing accurately.
- [ ] Turning WinShell off restores everything this change touches.
- [ ] No Windows resources, secrets or personal files are included.
