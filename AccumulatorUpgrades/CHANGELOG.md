# Changelog – Accumulator Upgrades

The newest entry is copied to `last_changes` in `metadata.lua` before upload; Mod Editor raises `version` itself.

## 1.00-002 – 2026-12-23
- First version: three research projects after Self-Sustaining Accumulators unlock Power Accumulator upgrades:
  Dense Cell Packing (+20% capacity, +20% maintenance), Fast Charge Circuits (+25% charging, -5% efficiency) and
  Superconducting Busbars (+25% output).
- Wireless Power Link: a fourth research, after Atomic Accumulator. Linked Atomic Accumulators on the same map share
  their stored power every hour without cables (up to 50 per hour each, 20% lost).
- Fixed before release: assert "Attempt to use an undefined global 'AccumulatorUpgrades'" when Mod Editor starts.
- Fixed before release: the tech tree drew arrows pointing the wrong way; they now point from the
  required research to the new one, and the connections go both ways, as the game's own.
- Fixed before release: buildings powered through a wireless link said "Must be connected to a Power producer" and
  could not get workers; a linked accumulator now counts as a producer.
- Fixed before release: a wireless transfer could stop an accumulator below 10% from discharging, so its grid lost power.
  Accumulators no longer send the last 10% either.
