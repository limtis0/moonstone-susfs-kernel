#!/usr/bin/env bash

config_symbol() {
    local line="$1"
    if [[ "$line" =~ ^[[:space:]]*#[[:space:]]*(CONFIG_[A-Za-z0-9_]+)[[:space:]]+is[[:space:]]+not[[:space:]]+set[[:space:]]*$ ]]; then
        printf '%s\n' "${BASH_REMATCH[1]}"
        return 0
    fi
    if [[ "$line" =~ ^[[:space:]]*(CONFIG_[A-Za-z0-9_]+)[[:space:]]*= ]]; then
        printf '%s\n' "${BASH_REMATCH[1]}"
        return 0
    fi
    return 1
}

config_value_from_line() {
    local line="$1"
    local value
    line="${line%"${line##*[![:space:]]}"}"
    if [[ "$line" =~ ^[[:space:]]*#[[:space:]]*CONFIG_[A-Za-z0-9_]+[[:space:]]+is[[:space:]]+not[[:space:]]+set$ ]]; then
        printf 'n\n'
        return 0
    fi
    if [[ "$line" =~ ^[[:space:]]*CONFIG_[A-Za-z0-9_]+[[:space:]]*=(.*)$ ]]; then
        value="${BASH_REMATCH[1]}"
        value="${value#"${value%%[![:space:]]*}"}"
        if [[ "$value" =~ ^\"(.*)\"$ ]]; then
            value="${BASH_REMATCH[1]}"
        fi
        printf '%s\n' "$value"
        return 0
    fi
    return 1
}

config_value() {
    local file="$1"
    local symbol="$2"
    require_file "$file"
    awk -v symbol="$symbol" '
        $0 ~ "^[[:space:]]*" symbol "=" {
            value = substr($0, index($0, "=") + 1)
            found = 1
            next
        }
        $0 ~ "^[[:space:]]*#[[:space:]]*" symbol "[[:space:]]+is[[:space:]]+not[[:space:]]+set[[:space:]]*$" {
            value = "n"
            found = 1
            next
        }
        END {
            if (found) {
                sub(/\r$/, "", value)
                print value
            }
        }
    ' "$file"
}

is_config_blank_or_comment() {
    [[ "$1" =~ ^[[:space:]]*(#.*)?$ ]]
}

write_config_value() {
    local config_tool="$1"
    local config_file="$2"
    local symbol="$3"
    local value="$4"
    case "$value" in
        y)
            "$config_tool" --file "$config_file" --enable "$symbol"
            ;;
        n)
            "$config_tool" --file "$config_file" --disable "$symbol"
            ;;
        m)
            "$config_tool" --file "$config_file" --module "$symbol"
            ;;
        *)
            if [[ "$value" =~ ^-?[0-9]+$ ]] || [[ "$value" =~ ^0[xX][0-9a-fA-F]+$ ]]; then
                "$config_tool" --file "$config_file" --set-val "$symbol" "$value"
            else
                "$config_tool" --file "$config_file" --set-str "$symbol" "$value"
            fi
            ;;
    esac
}

apply_config_line() {
    local kernel_dir="$1"
    local config_file="$2"
    local line="$3"
    local symbol
    local value
    local config_tool="$kernel_dir/scripts/config"
    if ! symbol="$(config_symbol "$line")"; then
        if is_config_blank_or_comment "$line"; then
            return 0
        fi
        die "invalid config line: $line"
    fi
    require_file "$config_tool"
    if ! value="$(config_value_from_line "$line")"; then
        die "invalid config line: $line"
    fi
    write_config_value "$config_tool" "$config_file" "$symbol" "$value"
}
