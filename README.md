# System Monitor for SwiftBar

A lightweight [SwiftBar](https://swiftbar.app/) plugin that shows CPU usage
and RAM usage in the macOS menu bar. Open the menu to see available RAM and the
top five processes by CPU and resident memory, including background processes.
It runs locally as a single Bash script, with no extra dependencies or
background service.

## Features

- See CPU and RAM usage in the menu bar, refreshed every 10 seconds.
- See available RAM and separate top-five CPU and RAM process lists in the menu.
- Switch between RAM percentage and used/total GiB. The choice persists locally.
- Use color as a quick signal: CPU usage or the macOS memory pressure level,
  whichever is more severe. Unavailable system readings display `--`.

## Getting started

Requires macOS 12 or later and [SwiftBar](https://swiftbar.app/). Choose a
**Plugin Folder** in SwiftBar, then copy the script there from this repository:

```bash
cp system-monitor.10s.sh "/path/to/your/Plugin Folder/"
chmod +x "/path/to/your/Plugin Folder/system-monitor.10s.sh"
```

SwiftBar will pick up the plugin and refresh it every 10 seconds. To update an
existing installation, copy the script to the same folder again; your RAM
display preference will be preserved.

By default, the bar shows CPU and used RAM as percentages. In the plugin menu,
choose **RAM usada/total** to show used/total GiB, or **RAM em %** to switch
back. The available RAM value is shown in the menu when readable. The
preference is stored at
`~/Library/Application Support/swiftbar-system-monitor/memory-mode`.

## How it works

- Overall CPU usage comes from the non-idle share reported by `top`.
- Available RAM is calculated from free, file-backed, and purgeable pages
  reported by `vm_stat`. Used RAM is physical memory (`sysctl`) minus that
  available amount, so reclaimable cache is not counted as used.
- The menu bar turns amber at 60% CPU usage and red at 85%, or according to the
  macOS memory pressure level (normal, warning, or critical), whichever is
  more severe. The RAM percentage alone does not trigger a warning.
- Individual processes come from `ps`. A process can exceed 100% CPU when
  using multiple cores. Its RAM figure is RSS (resident memory), which cannot
  be added up to reproduce system-wide used RAM.

The plugin does not group processes by app or keep a history. It needs no
elevated privileges. If a system reading is unavailable, it shows `--` rather
than reusing an old value.

## Testing and removal

Run the shell test suite from the repository:

```bash
bash test/plugin.sh
```

To uninstall, delete `system-monitor.10s.sh` from your SwiftBar Plugin Folder.
To remove the saved display preference as well, delete
`~/Library/Application Support/swiftbar-system-monitor/`.
