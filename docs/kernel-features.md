# Kernel features

Set in `configs/moonstone_susfs.fragment`, applied on top of `moonstone_defconfig` by `scripts/build.sh`.

| Feature | Config | State |
|---|---|---|
| BBR | `CONFIG_TCP_CONG_BBR=y`, `CONFIG_TCP_CONG_ADVANCED=y` | added |
| `fq` | `CONFIG_NET_SCH_FQ=y` | added |
| `fq_codel` | `CONFIG_NET_SCH_FQ_CODEL=y` | added |
| zram | `CONFIG_ZRAM=y` | already on |
| zstd | `CONFIG_ZSTD_COMPRESS=y`, `CONFIG_ZSTD_DECOMPRESS=y` | already on |
| PSI | `CONFIG_PSI=y` | already on |
| SCHEDSTATS | `CONFIG_SCHEDSTATS=y` | already on |
| TUN | `CONFIG_TUN=y` | already on |
| KSM | `# CONFIG_KSM is not set` | intentionally off |
| zram writeback | `# CONFIG_ZRAM_WRITEBACK is not set` | intentionally off |
| WireGuard | none | absent from 5.4 |
| Charge limit | none | bq25890 driver patch, not config |

## Net

BBR is selectable, not the default: `CONFIG_DEFAULT_TCP_CONG="cubic"` and `CONFIG_NET_SCH_DEFAULT` stays unset, so the default qdisc is unchanged. `fq` is the qdisc that honours BBR pacing.

Runtime, both reset by reboot:

```
sysctl -w net.core.default_qdisc=fq
sysctl -w net.ipv4.tcp_congestion_control=bbr
```

Check:

```
sysctl net.ipv4.tcp_congestion_control
sysctl net.core.default_qdisc
tc qdisc show
```

Whether BBR improves throughput or latency on SM6375 is unverified; no measurement has been made on this device.

## WireGuard

The in-kernel driver is absent from 5.4 and is not included here. Use `wireguard-go`, which runs in userspace over the existing `CONFIG_TUN=y`. A source backport of the 5.6 driver is possible but is not in this tree.

## Memory

zram, zstd, PSI and SCHEDSTATS are enabled by `moonstone_defconfig`. KSM and zram writeback are deliberately left off. Note that `configs/stock-5.4.259.config` has `CONFIG_ZRAM_WRITEBACK=y`; this kernel does not.

## Charging

The charge limit is a patch to the bq25890 charger driver. It has no `CONFIG_` switch and is not controlled by this fragment.
