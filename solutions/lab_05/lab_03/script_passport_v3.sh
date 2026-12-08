#!/bin/bash

# Каталог запуска скрипта
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

REPORT_FILE="${1:-PASSPORT/inventory.txt}"
LOG_DIR="PASSPORT/log"
TMP_DIR="PASSPORT/tmp"

# 1. Функция вывода справки
usage() {
    cat << USAGE_EOF
Использование: $0 [путь_к_файлу_отчета]
Параметры:
  [путь_к_файлу_отчета]  Путь для сохранения отчета (по умолчанию: PASSPORT/inventory.txt)
  -h, --help             Показать эту справку и выйти
USAGE_EOF
    exit 0
}

if [[ "$1" == "-h" || "$1" == "--help" ]]; then
    usage
fi

# 2. Функция обработки критических ошибок
die() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}"
}

# 3. Функция очистки временных файлов
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT INT TERM

# 4. Функция проверки привилегий
check_privileges() {
    if [[ $EUID -eq 0 ]]; then
        SUDO_CMD=""
        RUN_AS_MODE="root"
    elif id -nG 2>/dev/null | grep -qE '\b(sudo|wheel)\b'; then
        if ! command -v sudo >/dev/null 2>&1; then
            die "Утилита sudo не найдена в системе." 2
        fi

        # Валидируем полномочия sudo в открытую, без подавления запроса пароля
        echo "Запуск от пользователя $(whoami). Проверка прав sudo..."
        if sudo -v; then
            SUDO_CMD="sudo"
            RUN_AS_MODE="sudo (пользователь $(whoami))"
        else
            die "Пользователь $(whoami) состоит в группе sudo, но подтвердить привилегии не удалось." 2
        fi
    else
        die "Недостаточно прав для запуска. Пользователь $(whoami) не состоит в группе sudo и не является root." 2
    fi
}

# 5. Функция проверки наличия утилит
check_tool() {
    local cmd="$1"
    local pkg="$2"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Внимание: утилита '$cmd' не найдена. Рекомендуется установить пакет '$pkg'." >&2
        return 1
    fi
    return 0
}

# 6. Функция записи секции в итоговый отчет
write_section() {
    local title="$1"
    local file="$2"
    {
        echo "=== $title ==="
        if [[ -s "$file" ]]; then
            cat "$file"
        else
            echo "Нет данных"
        fi
        echo ""
    } >> "$REPORT_FILE"
}

# 7. Функция логирования
log_run() {
    mkdir -p "$LOG_DIR"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Версия формата отчёта: v3 | Отчёт: $REPORT_FILE | Запуск от: $(whoami) ($RUN_AS_MODE)" >> "$LOG_DIR/report.log"
}

# ==========================================
# ЭТАП 1: Проверка окружения и зависимостей
# ==========================================
check_privileges

# Проверка базовых инструментов
check_tool lscpu util-linux
check_tool lspci pciutils
check_tool dmidecode dmidecode
check_tool chage passwd
# Проверяем наличие lastlog2 (актуально для Debian 13+) или lastlog
if ! command -v lastlog2 >/dev/null 2>&1 && ! command -v lastlog >/dev/null 2>&1; then
    echo "Внимание: утилиты 'lastlog2'/'lastlog' не найдены. Рекомендуется установить пакет 'lastlog2'." >&2
fi

# Создаем временный каталог и каталог для отчета
mkdir -p "$TMP_DIR"
mkdir -p "$(dirname "$REPORT_FILE")"

# ==========================================
# ЭТАП 2: Сбор сырых данных во временные файлы
# ==========================================

# 1. Информация о хосте и режиме запуска
{
    echo "Дата: $(date)"
    echo "Хост: $(hostname)"
    echo "Режим запуска: $RUN_AS_MODE"
} > "$TMP_DIR/host.tmp"

# 2. Текущие пользователи
{ whoami; who; } > "$TMP_DIR/users.tmp"

# 3. Текущий каталог
{ pwd; ls; } > "$TMP_DIR/dir.tmp"

# 4. Ядро и ОС
uname -a > "$TMP_DIR/kernel.tmp"
cat /etc/os-release > "$TMP_DIR/os.tmp"

# 5. Процессор
if command -v lscpu > /dev/null 2>&1; then
    {
        echo "Модель: $(lscpu | grep -E '^Model name:' | sed -E 's/Model name:\s*//')"
        freq=$(lscpu | grep -E '^CPU max MHz|^CPU MHz' | head -n1 | sed -E 's/.*:\s*//')
        if [[ -z "$freq" ]]; then
            freq=$(lscpu | grep -E 'BIOS Model name' | grep -oE '[0-9]+\.[0-9]+GHz' | head -1)
            [[ -z "$freq" ]] && freq=$(grep -m1 'cpu MHz' /proc/cpuinfo | awk -F: '{printf "%.0f MHz", $2}')
        else
            freq="${freq} MHz"
        fi
        echo "Частота: $freq"
        echo "Логические ядра: $(lscpu | grep -E '^CPU\(s\):' | sed -E 's/CPU\(s\):\s*//')"
        echo "Кэш:"
        lscpu | grep -E 'L[1-4][a-z]? cache:' | sed -E 's/^/  /'
    } > "$TMP_DIR/cpu.tmp"
else
    echo "lscpu не установлена" > "$TMP_DIR/cpu.tmp"
fi

# 6. Память
grep -E 'MemTotal:' /proc/meminfo > "$TMP_DIR/memory.tmp"

# 7. DMI / BIOS
if command -v dmidecode > /dev/null 2>&1; then
    {
        echo "Плата: $($SUDO_CMD dmidecode -s baseboard-product-name 2>/dev/null || echo 'unknown')"
        echo "BIOS версия: $($SUDO_CMD dmidecode -s bios-version 2>/dev/null || echo 'unknown')"
        echo "BIOS дата: $($SUDO_CMD dmidecode -s bios-release-date 2>/dev/null || echo 'unknown')"
    } > "$TMP_DIR/dmi.tmp"
else
    echo "dmidecode не установлена" > "$TMP_DIR/dmi.tmp"
fi

# 8. PCI
if command -v lspci > /dev/null 2>&1; then
    lspci > "$TMP_DIR/pci.tmp"
else
    echo "lspci не установлена" > "$TMP_DIR/pci.tmp"
fi

# --- РАЗДЕЛЫ БЕЗОПАСНОСТИ ---

# 9. Пользователи (UID == 0 или UID >= 1000)
{
    printf "%-14s %-6s %-25s %-16s %s\n" "Имя" "UID" "Группы" "Смена пароля" "Последний вход"
    echo "---------------------------------------------------------------------------------------------------"
    getent passwd | awk -F: '$3 == 0 || $3 >= 1000 {print $1, $3}' | while read -r u uid; do
        grps=$(id -nG "$u" 2>/dev/null | tr ' ' ',')
        
        # Дата смены пароля (LC_ALL=C для независимости от языка)
        pwd_change=$(LC_ALL=C $SUDO_CMD chage -l "$u" 2>/dev/null | grep -i 'Last password change' | sed -E 's/.*:\s*//')
        [[ -z "$pwd_change" ]] && pwd_change="нет данных"
        
        # Определение последнего входа через lastlog2 / lastlog / lslogins
        last_in=""
        if command -v lastlog2 >/dev/null 2>&1; then
            last_raw=$(lastlog2 -u "$u" 2>/dev/null | tail -n 1)
            if echo "$last_raw" | grep -qiE 'Never|Никогда'; then
                last_in="Никогда"
            elif [[ -n "$last_raw" && "$last_raw" != *"Username"* ]]; then
                last_in=$(echo "$last_raw" | awk '{for(i=4;i<=NF;++i) printf "%s ", $i; print ""}' | sed 's/[ \t]*$//')
            fi
        elif command -v lastlog >/dev/null 2>&1; then
            last_raw=$(lastlog -u "$u" 2>/dev/null | tail -n 1)
            if echo "$last_raw" | grep -qiE 'Never|Никогда'; then
                last_in="Никогда"
            elif [[ -n "$last_raw" ]]; then
                last_in=$(echo "$last_raw" | awk '{print $(NF-4), $(NF-3), $(NF-2), $(NF-1), $NF}')
            fi
        elif command -v lslogins >/dev/null 2>&1; then
            last_in=$(lslogins -u -o USER,LAST-LOGIN --noheadings 2>/dev/null | awk -v user="$u" '$1 == user {print $2}')
        fi
        [[ -z "$last_in" ]] && last_in="нет данных"

        printf "%-14s %-6s %-25s %-16s %s\n" "$u" "$uid" "$grps" "$pwd_change" "$last_in"
    done
} > "$TMP_DIR/sec_users.tmp"

# 10. Параметры sshd
{
    if command -v sshd >/dev/null 2>&1; then
        sshd_t_out=$($SUDO_CMD sshd -T 2>/dev/null)
        params=("permitrootlogin" "port" "logingracetime" "maxauthtries" "passwordauthentication" "pubkeyauthentication")
        
        printf "%-25s %-15s %s\n" "Параметр" "Значение" "Источник"
        echo "------------------------------------------------------------------------------------"
        for p in "${params[@]}"; do
            val=$(echo "$sshd_t_out" | grep -Ei "^$p\s+" | awk '{print $2}')
            [[ -z "$val" ]] && val="не определено"
            
            # Проверяем с $SUDO_CMD, так как sshd_config может иметь права 600
            src="По умолчанию"
            for cfg in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
                [[ -f "$cfg" ]] || continue
                if $SUDO_CMD grep -Esi "^\s*${p}\b" "$cfg" >/dev/null 2>&1; then
                    src="Задан явно в конфигурации ($(basename "$cfg"))"
                    break
                fi
            done
            printf "%-25s %-15s [%s]\n" "$p" "$val" "$src"
        done
    else
        echo "sshd не установлен"
    fi
} > "$TMP_DIR/sec_sshd.tmp"

# 11. Топ-5 процессов по памяти
{
    ps -eo pid,ppid,user,%mem,cmd --sort=-%mem 2>/dev/null | head -n 6
} > "$TMP_DIR/sec_top_procs.tmp"

# 12. Подозрительные учётные записи
{
    suspicious=0
    # Поиск сторонних пользователей с UID 0 (кроме root)
    uid_zero=$(awk -F: '$3 == 0 && $1 != "root" {print $1}' /etc/passwd)
    if [[ -n "$uid_zero" ]]; then
        echo "ВНИМАНИЕ: Обнаружены сторонние пользователи с UID 0:"
        echo "$uid_zero"
        suspicious=1
    fi

    # Поиск пользователей с пустым паролем в shadow ($2 == "")
    empty_pass=$($SUDO_CMD awk -F: '$2 == "" {print $1}' /etc/shadow 2>/dev/null)
    if [[ -n "$empty_pass" ]]; then
        echo "ВНИМАНИЕ: Обнаружены пользователи с ПУСТЫМ паролем:"
        for u in $empty_pass; do
            echo "  - $u"
        done
        suspicious=1
    fi

    if [[ $suspicious -eq 0 ]]; then
        echo "Подозрительных учётных записей не обнаружено (нет скрытых UID 0 и пустых паролей)."
    fi
} > "$TMP_DIR/sec_suspicious.tmp"

# 13. Файлы с SUID в /usr/bin и /usr/sbin
{
    find /usr/bin /usr/sbin -type f -perm -4000 -exec ls -ld {} + 2>/dev/null | awk '{print $1, $3, $4, $9}'
} > "$TMP_DIR/sec_suid.tmp"

# ==========================================
# ЭТАП 3: Формирование итогового отчёта
# ==========================================
: > "$REPORT_FILE"

write_section "Информация о хосте" "$TMP_DIR/host.tmp"
write_section "Информация о пользователях" "$TMP_DIR/users.tmp"
write_section "Информация о каталоге" "$TMP_DIR/dir.tmp"
write_section "Ядро и разрядность" "$TMP_DIR/kernel.tmp"
write_section "Версия ОС" "$TMP_DIR/os.tmp"
write_section "Процессор" "$TMP_DIR/cpu.tmp"
write_section "Физическая память" "$TMP_DIR/memory.tmp"
write_section "Материнская плата и BIOS" "$TMP_DIR/dmi.tmp"
write_section "Устройства PCI" "$TMP_DIR/pci.tmp"
write_section "Пользователи" "$TMP_DIR/sec_users.tmp"
write_section "Параметры безопасности sshd" "$TMP_DIR/sec_sshd.tmp"
write_section "Топ-5 процессов по памяти" "$TMP_DIR/sec_top_procs.tmp"
write_section "Проверка подозрительных учётных записей" "$TMP_DIR/sec_suspicious.tmp"
write_section "Файлы с битом SUID (/usr/bin, /usr/sbin)" "$TMP_DIR/sec_suid.tmp"

# ==========================================
# ЭТАП 4: Логирование
# ==========================================
log_run

echo "Отчёт успешно сформирован: $REPORT_FILE"
