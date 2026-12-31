/**
  Public keys that sign my personal commits, one `allowed_signers` line each, for
  `git log --show-signature` (ssh signing). All are tagged `dev@juliusblank.de`, so
  commits verify as me whichever host signed them. Used by home/common.nix (Macs)
  and hosts/placidity/home.nix (the `claude` user, roadmap #95).

  The work key is NOT listed here: it signs only commits under the work includeIf
  paths on concinnity, verified via `custom.extraAllowedSigners`.
*/
''
  dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE6QO1pTcyRnhLUEBfx//MDIsM+APRr/Lniw/vXwzBWS
  dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE8Ng7SWMM85bS8nqmHqUZkEvgvrgNc/cnRLUIQyYDr3
  dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqzDzUYBHkpAe0EURy0G91tZMiUcoZAO4qjmBy/fbRQ
  dev@juliusblank.de ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEj1KCMP10sG6XKCwUnyRqVZbXRkPTmxxmNpcE9XNjSX
''
