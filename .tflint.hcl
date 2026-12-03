# Built-in terraform ruleset only: needs no plugin download, so it works offline.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
