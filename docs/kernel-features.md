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
| WireGuard | `CONFIG_WIREGUARD=y`, `# CONFIG_WIREGUARD_DEBUG is not set` | pinned 1.0.20220627, built-in |
| Charge limit | none | `patches/kernel/charge-limit.patch` |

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

Built in from `WireGuard/wireguard-linux-compat` tag `v1.0.20220627`, commit `18fbcd68a35a892527345dc5679d0b2d860ee004`. `scripts/fetch.sh` clones it to `work/wireguard`; `scripts/integrate.sh` copies `work/wireguard/src` to `drivers/net/wireguard` and wires the Kconfig source and Makefile object. `CONFIG_WIREGUARD=y` builds it into the kernel image, so there is no `wireguard.ko` to load.

The userspace tools `wg` and `wg-quick` are not part of the kernel and are not shipped in this repository. Install them from the ROM or package them separately.

## Memory

zram, zstd, PSI and SCHEDSTATS are enabled by `moonstone_defconfig`. KSM and zram writeback are deliberately left off. Note that `configs/stock-5.4.259.config` has `CONFIG_ZRAM_WRITEBACK=y`; this kernel does not.

## Charging

The charge limit is `patches/kernel/charge-limit.patch` on the bq25890 charger driver. It exposes `charge_control_start_threshold` and `charge_control_end_threshold` on `bq25890_charger`; point the Lineage Health limit paths there. It has no `CONFIG_` switch.
