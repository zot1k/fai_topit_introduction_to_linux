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
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Версия формата отчёта: v5 | Отчёт: $REPORT_FILE | Запуск от: $(whoami) ($RUN_AS_MODE)" >> "$LOG_DIR/report.log"
}

# Вспомогательная функция разбора пары KEY="VALUE" из вывода lsblk -P
parse_lsblk_line() {
    local line="$1"
    local key val
    LSBLK_NAME="" LSBLK_PATH="" LSBLK_SIZE="" LSBLK_MODEL=""
    LSBLK_PKNAME="" LSBLK_TYPE="" LSBLK_PTTYPE="" LSBLK_PARTUUID=""
    LSBLK_FSTYPE="" LSBLK_UUID="" LSBLK_LABEL="" LSBLK_MOUNTPOINT=""

    while [[ "$line" =~ ([A-Z0-9_%]+)=\"([^\"]*)\"(.*) ]]; do
        key="${BASH_REMATCH[1]}"
        val="${BASH_REMATCH[2]}"
        line="${BASH_REMATCH[3]}"
        case "$key" in
            NAME) LSBLK_NAME="$val" ;;
            PATH) LSBLK_PATH="$val" ;;
            SIZE) LSBLK_SIZE="$val" ;;
            MODEL) LSBLK_MODEL="$val" ;;
            PKNAME) LSBLK_PKNAME="$val" ;;
            TYPE) LSBLK_TYPE="$val" ;;
            PTTYPE) LSBLK_PTTYPE="$val" ;;
            PARTUUID) LSBLK_PARTUUID="$val" ;;
            FSTYPE) LSBLK_FSTYPE="$val" ;;
            UUID) LSBLK_UUID="$val" ;;
            LABEL) LSBLK_LABEL="$val" ;;
            MOUNTPOINT) LSBLK_MOUNTPOINT="$val" ;;
        esac
    done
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
if ! command -v lastlog2 >/dev/null 2>&1 && ! command -v lastlog >/dev/null 2>&1; then
    echo "Внимание: утилиты 'lastlog2'/'lastlog' не найдены. Рекомендуется установить пакет 'lastlog2'." >&2
fi

# Проверка инструментов подсистемы хранения
check_tool lsblk util-linux
check_tool blockdev util-linux
check_tool blkid util-linux
check_tool findmnt util-linux
check_tool df coreutils
check_tool pvs lvm2
check_tool docker docker-ce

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
    uid_zero=$(awk -F: '$3 == 0 && $1 != "root" {print $1}' /etc/passwd)
    if [[ -n "$uid_zero" ]]; then
        echo "ВНИМАНИЕ: Обнаружены сторонние пользователи с UID 0:"
        echo "$uid_zero"
        suspicious=1
    fi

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

# --- РАЗДЕЛЫ ПОДСИСТЕМЫ ХРАНЕНИЯ (v4) ---

# 14. Физические диски
{
    if command -v lsblk >/dev/null 2>&1; then
        printf "%-24s %-13s %-21s %-24s %s\n" "Устройство" "Объём" "Сектор (Б)" "Секторов" "Модель"
        echo "--------------------------------------------------------------------------------"
        LC_ALL=C lsblk -dn -e7 -P -o NAME,PATH,SIZE,MODEL 2>/dev/null | while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"
            dev_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
            disk_size="${LSBLK_SIZE:-—}"
            disk_model=$(echo "$LSBLK_MODEL" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')
            [[ -z "$disk_model" ]] && disk_model="—"

            if command -v blockdev >/dev/null 2>&1; then
                sec_size=$(LC_ALL=C $SUDO_CMD blockdev --getss "$dev_path" 2>/dev/null)
                sec_cnt=$(LC_ALL=C $SUDO_CMD blockdev --getsz "$dev_path" 2>/dev/null)
            else
                sec_size=""
                sec_cnt=""
            fi
            [[ -z "$sec_size" ]] && sec_size="—"
            [[ -z "$sec_cnt" ]] && sec_cnt="—"

            printf "%-14s %-8s %-14s %-16s %s\n" "$dev_path" "$disk_size" "$sec_size" "$sec_cnt" "$disk_model"
        done
    else
        echo "lsblk не установлена"
    fi
} > "$TMP_DIR/storage_disks.tmp"

# 15. Разделы (включая диски без разделов со значением «—»)
{
    if command -v lsblk >/dev/null 2>&1; then
        LC_ALL=C lsblk -n -e7 -P -o NAME,PATH,PKNAME,TYPE,SIZE,PTTYPE,PARTUUID 2>/dev/null > "$TMP_DIR/lsblk_parts_raw.tmp"
        declare -A disk_has_part
        declare -A disk_pttype
        declare -A seen_part

        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"
            if [[ "$LSBLK_TYPE" == "disk" ]]; then
                disk_pttype["$LSBLK_NAME"]="${LSBLK_PTTYPE:-—}"
            elif [[ "$LSBLK_TYPE" == "part" && -n "$LSBLK_PKNAME" ]]; then
                disk_has_part["$LSBLK_PKNAME"]=1
            fi
        done < "$TMP_DIR/lsblk_parts_raw.tmp"

        printf "%-20s %-16s %-14s %-15s %s\n" "Раздел" "Диск" "Размер" "Таблица" "PARTUUID"
        echo "----------------------------------------------------------------------------------------"

        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"
            if [[ "$LSBLK_TYPE" == "part" ]]; then
                part_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
                [[ -n "${seen_part[$part_path]}" ]] && continue
                seen_part["$part_path"]=1

                parent_dev="—"
                [[ -n "$LSBLK_PKNAME" ]] && parent_dev="/dev/$LSBLK_PKNAME"
                part_size="${LSBLK_SIZE:-—}"
                pt_type="$LSBLK_PTTYPE"
                if [[ -z "$pt_type" && -n "$LSBLK_PKNAME" ]]; then
                    pt_type="${disk_pttype[$LSBLK_PKNAME]}"
                fi
                if [[ ( -z "$pt_type" || "$pt_type" == "—" ) && -n "$LSBLK_PKNAME" ]] && command -v blkid >/dev/null 2>&1; then
                    pt_type=$(LC_ALL=C $SUDO_CMD blkid -s PTTYPE -o value "/dev/$LSBLK_PKNAME" 2>/dev/null)
                fi
                [[ -z "$pt_type" ]] && pt_type="—"

                part_uuid="$LSBLK_PARTUUID"
                if [[ -z "$part_uuid" ]] && command -v blkid >/dev/null 2>&1; then
                    part_uuid=$(LC_ALL=C $SUDO_CMD blkid -s PARTUUID -o value "$part_path" 2>/dev/null)
                fi
                [[ -z "$part_uuid" ]] && part_uuid="—"

                printf "%-14s %-12s %-8s %-8s %s\n" "$part_path" "$parent_dev" "$part_size" "$pt_type" "$part_uuid"
            elif [[ "$LSBLK_TYPE" == "disk" && -z "${disk_has_part[$LSBLK_NAME]}" ]]; then
                disk_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
                [[ -n "${seen_part[$disk_path]}" ]] && continue
                seen_part["$disk_path"]=1
                pt_type="${LSBLK_PTTYPE:-—}"
                printf "%-14s %-12s %-8s %-8s %s\n" "—" "$disk_path" "—" "$pt_type" "—"
            fi
        done < "$TMP_DIR/lsblk_parts_raw.tmp"
    else
        echo "lsblk не установлена"
    fi
} > "$TMP_DIR/storage_parts.tmp"

# 16. Файловые системы
{
    if command -v lsblk >/dev/null 2>&1; then
        LC_ALL=C lsblk -n -e7 -P -o NAME,PATH,TYPE,FSTYPE,UUID,LABEL,MOUNTPOINT 2>/dev/null > "$TMP_DIR/lsblk_fs_raw.tmp"
        LC_ALL=C df -hTP 2>/dev/null > "$TMP_DIR/df_raw.tmp"
        declare -A seen_fs

        printf "%-38s %-17s %-38s %-15s %-14s %-14s %s\n" "Устройство" "Тип ФС" "UUID" "Метка" "Размер" "Занято" "Исп.%"
        echo "-------------------------------------------------------------------------------------------------------------------"

        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"

            dev_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
            [[ -n "${seen_fs[$dev_path]}" ]] && continue

            fs_type="$LSBLK_FSTYPE"
            fs_uuid="$LSBLK_UUID"
            fs_label="$LSBLK_LABEL"

            # Дополняем данные из blkid при необходимости
            if [[ -z "$fs_type" && "$LSBLK_TYPE" != "lvm" ]] && command -v blkid >/dev/null 2>&1; then
                fs_type=$(LC_ALL=C $SUDO_CMD blkid -s TYPE -o value "$dev_path" 2>/dev/null)
            fi
            if [[ -z "$fs_uuid" && -n "$fs_type" ]] && command -v blkid >/dev/null 2>&1; then
                fs_uuid=$(LC_ALL=C $SUDO_CMD blkid -s UUID -o value "$dev_path" 2>/dev/null)
            fi
            if [[ -z "$fs_label" && -n "$fs_type" ]] && command -v blkid >/dev/null 2>&1; then
                fs_label=$(LC_ALL=C $SUDO_CMD blkid -s LABEL -o value "$dev_path" 2>/dev/null)
            fi

            # Показываем все разделы (в т.ч. без ФС -> «—»), LVM-тома с ФС и неразмеченные диски с ФС
            if [[ "$LSBLK_TYPE" == "lvm" && -z "$fs_type" ]]; then
                continue
            fi
            if [[ "$LSBLK_TYPE" == "disk" && -z "$fs_type" ]]; then
                continue
            fi
            seen_fs["$dev_path"]=1

            [[ -z "$fs_type" ]] && fs_type="—"
            [[ -z "$fs_uuid" ]] && fs_uuid="—"
            [[ -z "$fs_label" ]] && fs_label="—"

            df_size="—"
            df_used="—"
            df_pct="—"
            if [[ -n "$LSBLK_MOUNTPOINT" ]]; then
                df_line=$(awk -v mp="$LSBLK_MOUNTPOINT" 'NR>1 && $7 == mp {print $3, $4, $6; exit}' "$TMP_DIR/df_raw.tmp")
                if [[ -n "$df_line" ]]; then
                    read -r df_size df_used df_pct <<< "$df_line"
                fi
            fi

            printf "%-28s %-12s %-38s %-10s %-8s %-8s %s\n" "$dev_path" "$fs_type" "$fs_uuid" "$fs_label" "$df_size" "$df_used" "$df_pct"
        done < "$TMP_DIR/lsblk_fs_raw.tmp"
    else
        echo "lsblk не установлена"
    fi
} > "$TMP_DIR/storage_fs.tmp"

# 17. Точки монтирования и сверка с /etc/fstab
{
    if command -v findmnt >/dev/null 2>&1; then
        printf "%-36s %-37s %-11s %s\n" "Источник" "Точка монтирования" "Тип" "Опции"
        echo "----------------------------------------------------------------------------------------------------"
        LC_ALL=C findmnt -rn -o SOURCE,TARGET,FSTYPE,OPTIONS 2>/dev/null | awk '$1 ~ /^\/dev\//' | while read -r src tgt fst opts; do
            printf "%-28s %-20s %-8s %s\n" "$src" "$tgt" "$fst" "$opts"
        done

        echo ""
        echo "Сверка с /etc/fstab:"
        if [[ -r /etc/fstab ]]; then
            unmounted_cnt=0
            while IFS= read -r fstab_line; do
                # Убираем комментарии и пустые строки
                clean_line=$(echo "$fstab_line" | sed 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//')
                [[ -z "$clean_line" ]] && continue
                read -r f_spec f_tgt f_type f_opts _ <<< "$clean_line"
                [[ -z "$f_tgt" ]] && continue
                [[ "$f_type" == "swap" || "$f_tgt" == "none" || "$f_tgt" == "swap" ]] && continue

                if ! LC_ALL=C findmnt -rn -M "$f_tgt" >/dev/null 2>&1; then
                    echo "  [НЕ СМОНТИРОВАНО] $f_spec -> $f_tgt ($f_type, $f_opts)"
                    unmounted_cnt=$((unmounted_cnt + 1))
                fi
            done < /etc/fstab
            if [[ $unmounted_cnt -eq 0 ]]; then
                echo "  Все дисковые записи /etc/fstab смонтированы."
            fi
        else
            echo "  Файл /etc/fstab недоступен для чтения."
        fi
    else
        echo "findmnt не установлена"
    fi
} > "$TMP_DIR/storage_mounts.tmp"

# 18. LVM
{
    if command -v pvs >/dev/null 2>&1 && command -v vgs >/dev/null 2>&1 && command -v lvs >/dev/null 2>&1; then
        pvs_raw=$(LC_ALL=C $SUDO_CMD pvs --noheadings --separator '|' -o pv_name,vg_name,pv_fmt,pv_attr,pv_size,pv_free 2>/dev/null | sed 's/^[[:space:]]*//')
        vgs_raw=$(LC_ALL=C $SUDO_CMD vgs --noheadings --separator '|' -o vg_name,pv_count,lv_count,vg_attr,vg_size,vg_free 2>/dev/null | sed 's/^[[:space:]]*//')
        lvs_raw=$(LC_ALL=C $SUDO_CMD lvs -a --noheadings --separator '|' -o lv_name,vg_name,lv_size,lv_attr,segtype,copy_percent,devices 2>/dev/null | sed 's/^[[:space:]]*//')

        if [[ -z "$pvs_raw" && -z "$vgs_raw" && -z "$lvs_raw" ]]; then
            echo "LVM не используется"
        else
            echo "[Физические тома (PV)]"
            if [[ -n "$pvs_raw" ]]; then
                printf "%-16s %-10s %-6s %-6s %-10s %s\n" "PV" "VG" "Fmt" "Attr" "PSize" "PFree"
                echo "$pvs_raw" | awk -F'|' '{
                    for(i=1;i<=6;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                    printf "%-16s %-10s %-6s %-6s %-10s %s\n", $1, $2, $3, $4, $5, $6
                }'
            else
                echo "Нет физических томов"
            fi

            echo ""
            echo "[Группы томов (VG)]"
            if [[ -n "$vgs_raw" ]]; then
                printf "%-12s %-5s %-5s %-8s %-10s %s\n" "VG" "#PV" "#LV" "Attr" "VSize" "VFree"
                echo "$vgs_raw" | awk -F'|' '{
                    for(i=1;i<=6;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                    printf "%-12s %-5s %-5s %-8s %-10s %s\n", $1, $2, $3, $4, $5, $6
                }'
            else
                echo "Нет групп томов"
            fi

            echo ""
            echo "[Логические тома (LV)]"
            if [[ -n "$lvs_raw" ]]; then
                printf "%-22s %-10s %-8s %-12s %-13s %-9s %s\n" "LV" "VG" "LSize" "Attr" "Тип" "Cpy%Sync" "Устройства"
                echo "$lvs_raw" | awk -F'|' '{
                    for(i=1;i<=7;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                    printf "%-22s %-10s %-8s %-12s %-10s %-9s %s\n", $1, $2, $3, $4, $5, $6, $7
                }'
            else
                echo "Нет логических томов"
            fi
        fi
    else
        echo "LVM не используется"
    fi
} > "$TMP_DIR/storage_lvm.tmp"

# --- РАЗДЕЛ КОНТЕЙНЕРИЗАЦИИ (v5) ---

# 19. Docker
{
    if ! command -v docker >/dev/null 2>&1; then
        echo "Docker не установлен"
    elif ! systemctl is-active --quiet docker 2>/dev/null; then
        echo "Docker установлен, служба не запущена"
    else
        client_ver=$(LC_ALL=C $SUDO_CMD docker version --format '{{.Client.Version}}' 2>/dev/null)
        server_ver=$(LC_ALL=C $SUDO_CMD docker version --format '{{.Server.Version}}' 2>/dev/null)
        echo "Версия клиента: ${client_ver:-—}"
        echo "Версия сервера: ${server_ver:-—}"

        echo ""
        echo "[Образы]"
        images_raw=$(LC_ALL=C $SUDO_CMD docker images --format '{{.Repository}}|{{.Tag}}|{{.ID}}|{{.Size}}' 2>/dev/null)
        if [[ -n "$images_raw" ]]; then
            printf "%-30s %-22s %-16s %s\n" "Репозиторий" "Тег" "ID" "Размер"
            echo "--------------------------------------------------------------------------------"
            echo "$images_raw" | awk -F'|' '{
                for(i=1;i<=4;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                printf "%-20s %-19s %-14s %s\n", $1, $2, $3, $4
            }'
        else
            echo "Образов нет"
        fi

        echo ""
        echo "[Запущенные контейнеры]"
        ps_raw=$(LC_ALL=C $SUDO_CMD docker ps --format '{{.ID}}|{{.Names}}|{{.Image}}|{{.Status}}|{{.Ports}}' 2>/dev/null)
        if [[ -n "$ps_raw" ]]; then
            printf "%-16s %-15s %-33s %-24s %s\n" "ID" "Имя" "Образ" "Статус" "Порты"
            echo "----------------------------------------------------------------------------------------------------"
            echo "$ps_raw" | awk -F'|' '{
                for(i=1;i<=5;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                printf "%-14s %-12s %-28s %-18s %s\n", $1, $2, $3, $4, $5
            }'
        else
            echo "Запущенных контейнеров нет"
        fi
    fi
} > "$TMP_DIR/docker.tmp"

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
write_section "Диски" "$TMP_DIR/storage_disks.tmp"
write_section "Разделы" "$TMP_DIR/storage_parts.tmp"
write_section "Файловые системы" "$TMP_DIR/storage_fs.tmp"
write_section "Точки монтирования" "$TMP_DIR/storage_mounts.tmp"
write_section "LVM" "$TMP_DIR/storage_lvm.tmp"
write_section "Docker" "$TMP_DIR/docker.tmp"

# ==========================================
# ЭТАП 4: Логирование
# ==========================================
log_run

echo "Отчёт успешно сформирован: $REPORT_FILE"
