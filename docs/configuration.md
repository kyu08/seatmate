# Configuration
seatmate reads two files in `~/.config/seatmate/` (`$XDG_CONFIG_HOME/seatmate/`, or the directory in `$SEATMATE_CONFIG_DIR`). The first tour creates both with only a comment in them, so the defaults below apply until you add something.

- `config.yaml`: settings. `seatmate-nv` reads them itself
- `instructions.md`: guidance in your own words that the agent follows on every tour (step size, what to always show, language of the notes, ...). It is never parsed as settings

```yaml
# config.yaml
navigation: keys
typing_speed: normal
keys:
  find_file: <leader>ff
```

## Settings
| Setting | Values | Default |
|---|---|---|
| `navigation` | `direct`, `keys` | `direct` |
| `typing_speed` | `fast`, `normal`, `slow` | `fast` |
| `key_delay` | seconds | from `typing_speed` |
| `type_delay` | seconds | from `typing_speed` |
| `keys.<action>` | keys in Vim notation | detected from your keymaps |

Only plain values are read: one setting per line, `keys:` as the only map, optional quotes and `#` comments. Values that are not valid fall back to the default.

### navigation
- `direct`: opens each place with `:edit +<line> <path>`, without pickers. The agent already knows the file and line of each step, so this is the fastest
- `keys`: moves with your own keymaps and picker (go to definition, references, find file), so you see how to get there. The first tour reads your keymaps once to find them

### typing_speed, key_delay, type_delay
`key_delay` is the pause between the keys of a command (`gd`, `<leader>p`), `type_delay` the pause between typed characters (a search or a picker query). `typing_speed` sets both; a number in `key_delay` or `type_delay` wins over it.

| `typing_speed` | `key_delay` | `type_delay` |
|---|---|---|
| `fast` | 0.04 | 0.015 |
| `normal` | 0.15 | 0.06 |
| `slow` | 0.3 | 0.12 |

### keys
With `navigation: keys`, seatmate builds a table of the keys it moves with from your keymaps, one entry per action (`find_file`, `definition`, `references`, ...). An entry under `keys:` replaces the detected one, e.g. when seatmate picked the wrong mapping. The actions are listed in the "Action table" section of [SKILL.md](../skills/seatmate/SKILL.md#action-table).

## Environment variables
They win over `config.yaml`: `NV_NAVIGATION`, `NV_TYPING_SPEED`, `NV_KEY_DELAY`, `NV_TYPE_DELAY`.
