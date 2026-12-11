![fw-fan-smooth](assets/banner.webp)

# fw-fan-smooth

Smoothed fan control with hysteresis for Framework laptops on Linux.

The CPU spikes to 90–100 °C in a second or two under bursty load (one busy thread turboing is enough), then drops back.
This service makes the fan respond to sustained heat, smoothly, without chasing every spike.

## Why

On the Framework Laptop 13 Pro (Intel Core Ultra Series 3), `framework_tool --thermalget` shows the stock EC fan table:

```
sensor  warn  high  halt   fan_off fan_max   name
  0        -    88     98     40      75     local_f75397@4c
  1        -    88     98     40      78     cpu_f75303@4d
  2        -    50     60     40      50     battery_temp@b
  3        -    87     97     40      50     ddr_f75303@4d
  4        -   120    127    103     105     peci-temp
```

The fan follows whichever sensor asks for the most.
The CPU die sensor (`peci-temp`) only starts asking at 103 °C, above the CPU's 100 °C throttle point, so in practice the fan follows slow board thermistors.
The CPU can sit at 100 °C while the fan stays around 40 %.

Lowering the EC's own `peci-temp` thresholds (e.g. `framework_tool --thermalset 4 -1 -1 -1 90 100`) makes things worse.
The EC follows the raw die temperature second by second, so the fan revs up and down constantly and can briefly stop when the temperature dips.

## What it does

- **Smoothing.** It follows the CPU temperature averaged over a few seconds (rises in ~4 s, falls in ~12 s), so short spikes barely move the fan.
- **Hysteresis.** Boost turns on when the smoothed CPU temperature reaches **90 °C** and stays on until it falls to **80 °C**.
- **Curve.** While boosting, the fan runs at 45 % at 80 °C, rising linearly to 100 % at 100 °C.
- **Rate limits.** The fan speeds up by at most 3 % per second and slows down by at most 1 % per second.
- **Board sensors keep the EC's fan table as a floor.** Memory, battery and chassis sensors still get at least the cooling the EC would give them. The table is read from `framework_tool --thermalget` at startup.
- **Fail-safe.** On stop, crash, or repeated sensor read failures, the fan is handed back to the EC's automatic control (`pwm1_enable=2`).

It talks to the fan through the kernel's `cros_ec_hwmon` driver (`/sys/class/hwmon/hwmonN/pwm1`).
It doesn't change any EC settings, so uninstalling or rebooting without it leaves the stock behaviour.

## Requirements

- A Framework laptop whose kernel `cros_ec_hwmon` driver exposes fan control (`pwm1_enable` under the `cros_ec` hwmon device). Check with `ls /sys/class/hwmon/*/pwm1_enable`.
- `python3`.
- [`framework_tool`](https://github.com/FrameworkComputer/framework-system), which reads the EC fan table. Arch: `pacman -S framework-system`. Without it, set `BASELINE` in the config.

## Install

```sh
git clone https://github.com/katulevskiy/fw-fan-smooth
cd fw-fan-smooth
sudo ./install.sh
```

Watch it:

```sh
journalctl -u fw-fan-smooth -f    # boost on/off events
sensors                           # live temps and fan RPM
```

Try it without touching the fan first:

```sh
sudo python3 fw-fan-smooth --dry-run
```

## Configure

Edit `/etc/fw-fan-smooth.conf`, then `sudo systemctl restart fw-fan-smooth`.

| key | default | meaning |
|---|---|---|
| `ON_AT` | 90 | smoothed CPU °C that turns boost on |
| `OFF_AT` | 80 | boost stays on until smoothed CPU °C falls to this |
| `BOOST_MIN` | 45 | fan % at `OFF_AT` while boosting |
| `BOOST_FULL_AT` | 100 | smoothed CPU °C where the fan reaches 100 % |
| `TAU_UP` / `TAU_DOWN` | 4 / 12 | smoothing time constants, seconds |
| `SLEW_UP` / `SLEW_DOWN` | 3 / 1 | max fan change, % per second |
| `PANIC_RAW` | 104 | raw CPU °C that forces 100 % immediately |
| `CPU_SENSOR` | auto | EC label (`peci-temp`, …), `coretemp` or `k10temp` |
| `BASELINE` | auto | `auto` (EC table) or `label:fan_off:fan_max, …` |

For a quieter fan, lower `BOOST_MIN` (e.g. 30) or raise `ON_AT`.
For a cooler CPU, lower `ON_AT`/`OFF_AT`.

## Uninstall

```sh
sudo ./install.sh uninstall
```

## Tested on

- Framework Laptop 13 Pro (Intel Core Ultra X9 388H), BIOS 03.04, EC `sakura-3.0.4`, Linux 7.3, framework_tool 0.6.7.

Other models should work if they have `cros_ec_hwmon` fan control, but they're untested.
On AMD boards the EC has no `peci-temp`, so it falls back to the kernel's `k10temp`.
Reports and PRs are welcome.

Use at your own risk: while it runs, this service sets the fan speed instead of the EC.
The CPU still protects itself (it throttles at its temperature limit), and the EC's own over-temperature limits stay in place.

## License

MIT
