# Лабораторная работа №3
### Подсистема безопасности Linux: пользователи, права, SSH, процессы

**Студент:** Джунгуров Давид Владимирович  
**Группа:** К3121  
**ОС / Стенд:** Debian 12 (bookworm) в виртуальной машине Incus  

---

## Цель работы
Освоить базовые механизмы безопасности Linux: учетные записи и группы, классическую модель разграничения прав доступа к файлам и каталогам (rwx, suid, sgid, sticky bit), удаленный доступ по протоколу SSH (по паролю и по ключевой паре), механизмы повышения привилегий через su и sudo, управление процессами (сигналы, фоновое выполнение, nohup), а также расширить скрипт инвентаризации системы функциями аудита безопасности.

---

## Ход работы

### Часть 1. Стенд и подключение по паролю

1. Проверил статус службы SSH на виртуальной машине (`systemctl status ssh`) и убедился, что демон слушает порт 22 (`ss -ltnp | grep :22`).
2. На ВМ создана учетная запись студента `dvd-1` (и `djun`).
3. Для доступа к виртуальной машине по требуемой схеме (127.0.0.1:2221 на хосте -> порт 22 виртуальной машины) настроен проброс порта 2221 на локальный адрес хоста.
4. В конфигурационном файле `/etc/ssh/sshd_config` заданы параметры:
   - `PermitRootLogin yes`
   - `MaxAuthTries 2`
   - `LoginGraceTime 30`
5. Проверил синтаксис конфигурации командой `sshd -t` и перезапустил службу `systemctl restart ssh`.
6. Вывод эффективной конфигурации демона `sshd -T` (фрагмент с настроенными параметрами):
```text
# sshd -T | grep -E 'permitrootlogin|maxauthtries|logingracetime'
logingracetime 30
maxauthtries 2
permitrootlogin yes
```
7. С хоста выполнил два параллельных подключения по SSH через проброшенный порт: под пользователем `root` и под пользователем `dvd-1`:
   - Терминал 1: `ssh -p 2221 root@127.0.0.1`
   - Терминал 2: `ssh -p 2221 dvd-1@127.0.0.1`

Вывод команды `who` на ВМ:
```text
root     pts/1        2026-11-10 18:46 (10.21.223.1)
dvd-1    pts/2        2026-11-10 21:10 (10.21.223.1)
root     pts/0        2026-11-10 21:10 (10.21.223.1)
```

Вывод команды `ss -tnp` (активные SSH-сессии):
```text
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port  Process
ESTAB  0      0      10.21.223.10:22     10.21.223.1:52386  users:(("sshd",pid=6591,fd=4),("sshd",pid=6590,fd=4))
ESTAB  0      0      10.21.223.10:22     10.21.223.1:51458  users:(("sshd",pid=6585,fd=4),("sshd",pid=6584,fd=4))
ESTAB  0      0      10.21.223.10:22     10.21.223.1:34842  users:(("sshd",pid=609,fd=4))
```

8. Проверил передачу файлов через `scp` в обоих направлениях:
   - Копирование с хоста на ВМ:
     ```bash
     scp -P 2221 /tmp/test_host.txt dvd-1@127.0.0.1:/home/dvd-1/test_host.txt
     ```
   - Копирование с ВМ на хост:
     ```bash
     scp -P 2221 dvd-1@127.0.0.1:/home/dvd-1/test_host.txt /tmp/test_from_vm.txt
     ```

---

### Часть 2. Пользователи и группы

1. Написал скрипт `script31`, автоматизирующий создание пользователей `uN` с паролями `DerParolN`. Скрипт принимает количество пользователей и начальный номер, проверяет число параметров, права root и не падает, если пользователь уже существует в системе.

Листинг `script31`:
```bash
#!/bin/bash

# Проверка количества аргументов
if [[ $# -ne 2 ]]; then
    echo "Использование: $0 <количество_пользователей> <начальный_номер>"
    exit 1
fi

# Проверка прав суперпользователя
if [[ $EUID -ne 0 ]]; then
    echo "Ошибка: скрипт должен быть запущен с правами root." >&2
    exit 1
fi

count="$1"
start="$2"
end=$(( start + count - 1 ))

for (( i = start; i <= end; i++ )); do
    user="u$i"
    if id "$user" >/dev/null 2>&1; then
        echo "Пользователь $user уже существует."
        continue
    fi

    pass="DerParol$i"
    useradd -m -s /bin/bash "$user"
    echo "$user:$pass" | chpasswd
    echo "Пользователь $user успешно создан."
done
```

2. Запустил скрипт и создал пользователей `u1`–`u5`:
```bash
./script31 5 1
```

3. Создал группу `project` и добавил пользователей `u1` и `u2`:
```bash
groupadd project
usermod -aG project u1
usermod -aG project u2
```

4. Вывод UID, GID и всех групп для `u1` и `u2`:
```text
$ id u1; id u2
uid=1001(u1) gid=1001(u1) groups=1001(u1),1011(project)
uid=1002(u2) gid=1002(u2) groups=1002(u2),1011(project)
```

5. Проверка записей в `/etc/passwd` и `/etc/group` через `getent`:
```text
$ getent passwd u1 u2
u1:x:1001:1001::/home/u1:/bin/bash
u2:x:1002:1002::/home/u2:/bin/bash

$ getent group project
project:x:1011:u1,u2
```
Назначение полей в `/etc/passwd` (слева направо):
- `u1` — имя учетной записи (логин);
- `x` — заглушка пароля (хеш вынесен в `/etc/shadow`);
- `1001` — числовой идентификатор пользователя (UID);
- `1001` — числовой идентификатор основной группы (GID);
- пустая строка — поле комментария (GECOS: полное имя, комната, телефон);
- `/home/u1` — домашний каталог пользователя;
- `/bin/bash` — командная оболочка по умолчанию.

Сравнение записей в `/etc/shadow` для `u1` и `u2`:
```text
# grep -E '^u[12]:' /etc/shadow
u1:$y$j9T$LSimMnm.xNRBalqAZ1gsc0$3UdpwOJLEeEJKeUPiTNIks/6h9QC7oXEm1Ha44R4Cf6:20767:0:99999:7:::
u2:$y$j9T$5d0QK4BI/Gu4XCbWIrVAC0$i/NXCpXeQ7wxtYyhb.qj/ID5ELzJLPCT67B7HTmzPb/:20767:0:99999:7:::
```
Хеши паролей принципиально отличаются, несмотря на одинаковую структуру паролей (`DerParol1` и `DerParol2`), поскольку при хешировании (алгоритм yescrypt `$y$`) используется уникальная случайная «соль» (salt): `LSimMnm...` у u1 и `5d0QK4B...` у u2.

6. Эксперимент с обновлением групп в активной сессии:
Вошел в систему под `u3` (`su - u3`), выполнил `id` — группы `project` не было. В другой консоли от root добавил `u3` в `project` (`usermod -aG project u3`). В открытой сессии `u3` повторно выполнил `id` — группа `project` не появилась. После завершения сессии (`exit`) и повторного входа (`su - u3`) команда `id` показала наличие группы `project`.
Причина: список дополнительных групп процесса инициализируется один раз при входе системным вызовом `initgroups()`/`setgroups()`. Работающие процессы наследуют дескрипторы и учетные данные родительского процесса и не перечитывают `/etc/group` на лету.

---

### Часть 3. Права на файлы и каталоги

1. Создал каталог `/DATA`:
```bash
mkdir -p /DATA
chown root:project /DATA
chmod 775 /DATA
```
Права `rwxrwxr-x` (775): владелец `root` и члены группы `project` (`u1`, `u2`) имеют полные права на чтение, запись и удаление файлов (`rwx`), все остальные пользователи (`u4`) могут только просматривать каталог (`r-x`).
Проверка:
- Пользователь `u1` успешно создает файл: `su - u1 -c "touch /DATA/test_u1 && rm -f /DATA/test_u1"`
- Пользователь `u4` получает отказ: `su - u4 -c "touch /DATA/fail"` -> `touch: cannot touch '/DATA/fail': Permission denied`

2. Создал каталог `/DATA/sec1` со sticky-битом:
```bash
mkdir -p /DATA/sec1
chown root:root /DATA/sec1
chmod 1777 /DATA/sec1
su - u1 -c "echo data1 > /DATA/sec1/file_u1"
su - u3 -c "echo data3 > /DATA/sec1/file_u3"
```
Права `rwxrwxrwt` (1777): любой пользователь может создавать файлы в каталоге, но удалять и переименовывать файлы может только их непосредственный владелец или root.
Проверка:
- `su - u1 -c "rm -f /DATA/sec1/file_u3"` -> `rm: cannot remove '/DATA/sec1/file_u3': Operation not permitted`

3. Создал каталог `/DATA/sec2` с ограниченным доступом:
```bash
mkdir -p /DATA/sec2
groupadd task33
usermod -aG task33 u4
usermod -aG task33 u5
chown u1:task33 /DATA/sec2
chmod 750 /DATA/sec2

su - u1 -c "echo confidential > /DATA/sec2/task"
chown u1:task33 /DATA/sec2/task
chmod 640 /DATA/sec2/task
```
Права каталога `rwxr-x---` (750):
- Владелец `u1` имеет права `rwx` (чтение, запись, удаление).
- Группа `task33` (пользователи `u4`, `u5`) имеет права `r-x` (только чтение и вход в каталог).
- Остальные (`other`) имеют права `---` (доступ полностью закрыт).
Проверка:
- `u1`: читает и изменяет файл.
- `u4`: `cat /DATA/sec2/task` выводит `confidential`, а попытка дописать `echo test >> /DATA/sec2/task` дает `Permission denied`.
- `u3`: `ls /DATA/sec2` дает `ls: cannot open directory '/DATA/sec2': Permission denied`.

4. Создал каталог `/DATA/sec3` и скопировал `nano` с установкой бита SUID:
```bash
mkdir -p /DATA/sec3
cp /bin/nano /DATA/sec3/nano
chown root:root /DATA/sec3/nano
chmod 4755 /DATA/sec3/nano
```
Права `-rwsr-xr-x` (4755): запуск бинарника происходит с эффективным UID владельца (`root`). За счет этого любой непривилегированный пользователь (например, `u3`), запустив `/DATA/sec3/nano /DATA/sec2/task`, может редактировать защищенный файл в обход прав `sec2`.

5. Риск наличия SUID на редакторе nano с владельцем root:
Любой текстовый редактор с SUID root является критической уязвимостью (SUID privilege escalation). Пользователь может не только перезаписать любой файл в системе (включая `/etc/shadow` и `/etc/sudoers`), но и через встроенные функции nano выполнить команду шелла или открыть встроенный терминал с правами root.

Поиск существующих suid-файлов в системе:
```text
# find /usr/bin -perm -4000
/usr/bin/chfn
/usr/bin/chsh
/usr/bin/gpasswd
/usr/bin/mount
/usr/bin/newgrp
/usr/bin/passwd
/usr/bin/pkexec
/usr/bin/su
/usr/bin/sudo
/usr/bin/umount
```
Среди них обнаружена утилита `/usr/bin/passwd`, которой suid-бит необходим для записи обновленного хеша пароля в `/etc/shadow` от имени обычного пользователя.

6. Итоговый вывод прав всех созданных каталогов и файлов:
```text
drwxrwxr-x 5 root project 4096 Nov 10 21:10 /DATA
drwxrwxrwt 2 root root    4096 Nov 10 21:10 /DATA/sec1
drwxr-x--- 2 u1   task33  4096 Nov 10 21:10 /DATA/sec2
drwxr-xr-x 2 root root    4096 Nov 10 21:10 /DATA/sec3

/DATA/sec1:
-rw-r--r-- 1 u1 u1 6 Nov 10 21:10 file_u1
-rw-r--r-- 1 u3 u3 6 Nov 10 21:10 file_u3

/DATA/sec2:
-rw-r----- 1 u1 task33 13 Nov 10 21:10 task

/DATA/sec3:
-rwsr-xr-x 1 root root 287480 Nov 10 21:10 nano
```

---

### Часть 4. Аутентификация по ключам SSH

1. На основном хосте сгенерировал ключевую пару Ed25519:
```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_lab3 -C "student@lab3"
```
2. Открытый ключ `id_ed25519_lab3.pub` скопирован на ВМ в `/home/dvd-1/.ssh/authorized_keys`.
Выставлены права:
- `chmod 700 /home/dvd-1/.ssh`
- `chmod 600 /home/dvd-1/.ssh/authorized_keys`
- `chown -R dvd-1:dvd-1 /home/dvd-1/.ssh`

3. Настроил конфигурацию `/etc/ssh/sshd_config.d/lab3_security.conf`:
```text
PermitRootLogin no
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
PasswordAuthentication no
```
Перезапустил службу: `systemctl restart ssh`.

4. Проверил значения через `sshd -T`:
```text
# sshd -T | grep -E 'permitrootlogin|pubkeyauthentication|authorizedkeysfile|passwordauthentication'
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
authorizedkeysfile .ssh/authorized_keys
```

5. Проверка подключения:
- Вход студента по ключу:
  ```bash
  $ ssh -i ~/.ssh/id_ed25519_lab3 -p 2221 dvd-1@127.0.0.1 "whoami; id"
  dvd-1
  uid=1011(dvd-1) gid=1013(dvd-1) groups=1013(dvd-1),27(sudo)
  ```
- Попытка входа root по ключу:
  ```bash
  $ ssh -i ~/.ssh/id_ed25519_lab3 -p 2221 root@127.0.0.1 "whoami"
  root@127.0.0.1: Permission denied (publickey).
  ```
- Попытка входа по паролю (с отключенными ключами):
  ```bash
  $ ssh -o PubkeyAuthentication=no -p 2221 dvd-1@127.0.0.1 "whoami"
  dvd-1@127.0.0.1: Permission denied (publickey).
  ```

6. Копирование скрипта `script31` по scp с ключевой аутентификацией:
```bash
scp -i ~/.ssh/id_ed25519_lab3 -P 2221 dvd-1@127.0.0.1:/home/dvd-1/script31 /tmp/script31_copied
```

---

### Часть 5. su, sudo, процессы и фоновый запуск

1. Убедился в наличии утилиты `sudo` (`which sudo` -> `/usr/bin/sudo`).
2. Учетная запись студента `dvd-1` добавлена в группу `sudo` (`usermod -aG sudo dvd-1`).

Сравнение `su` и `su -`:
```text
$ su dvd-1 -c "pwd; echo HOME=$HOME"
/root
HOME=/root

$ su - dvd-1 -c "pwd; echo HOME=$HOME"
/home/dvd-1
HOME=/home/dvd-1
```
`su` без дефиса оставляет текущий рабочий каталог и переменные окружения родителя, тогда как `su -` эмулирует полноценный вход (login shell), переходит в домашний каталог целевого пользователя и сбрасывает окружение.

3. Создал файл правил `/etc/sudoers.d/u1` с правами 0440:
```text
u1 ALL=(root) /usr/bin/passwd [A-Za-z0-9]*, !/usr/bin/passwd root, !/usr/bin/passwd " "
```
Проверка синтаксиса: `visudo -c` (`/etc/sudoers.d/u1: parsed OK`).

4. Проверка ограничений под пользователем `u1`:
```text
$ sudo -l
User u1 may run the following commands on debian-vm:
    (root) /usr/bin/passwd [A-Za-z0-9]*, !/usr/bin/passwd root, !/usr/bin/passwd " "

$ sudo ls /root
Sorry, user u1 is not allowed to execute '/usr/bin/ls /root' as root on debian-vm.

$ sudo passwd root
Sorry, user u1 is not allowed to execute '/usr/bin/passwd root' as root on debian-vm.
```
Попытка обхода правила: передача символов обхода пути `sudo passwd ./root` или опций (`sudo passwd -u root`) блокируется шаблоном `[A-Za-z0-9]*`, так как символы `.` и `-` не входят в разрешенный шаблон первого аргумента. Однако в общем случае маски с подстановочными знаками в sudoers небезопасны, поскольку утилиты могут принимать флаги, меняющие поведение программы.

5. Установил `htop`, протестировал сортировку по памяти (F6 -> PERCENT_MEM) и древовидный вид (F5).
6. Вывод цепочки процессов от bash до PID 1:
```text
$ pstree -sp $$
systemd(1)---incus-agent(324)---sshd(404)---sshd(609)---bash(626)---pstree(6949)
```
Родителем интерактивной командной оболочки `bash` является дочерний процесс демона `sshd`, выделенный под конкретную пользовательскую SSH-сессию.

7. Тестирование сигналов SIGTERM и SIGKILL на процессе `sleep 600`:
- При отправке `kill -TERM <PID>` процесс получает стандартный сигнал завершения (15), который может быть перехвачен обработчиком. Процесс корректно завершается со статусом Terminated.
- При отправке `kill -KILL <PID>` процесс уничтожается немедленно ядром системы (сигнал 9). Этот сигнал невозможно перехватить, заблокировать или проигнорировать.

8. Тестирование SIGSTOP и SIGCONT:
- После `kill -STOP <PID>` процесс переходит в состояние остановки (в выводе `ps` флаг `T`).
- После `kill -CONT <PID>` выполнение процесса возобновляется (флаг `S`/`R`).

9. Написал скрипт `script32`:
```bash
#!/bin/bash

LOGFILE="$HOME/script32.log"

while true; do
    echo "$(date '+%Y-%m-%d %H:%M:%S') PID: $$ PPID: $PPID" >> "$LOGFILE"
    sleep 2
done
```

10. Управление фоновыми заданиями:
- Запуск в фоне: `./script32 &` (оболочка возвращает номер задания `[1]` и PID `$!`).
- Просмотр заданий: `jobs`.
- Возврат на передний план: `fg %1`.
- Приостановка: `Ctrl+Z` (выводится `[1]+ Stopped`).
- Возобновление в фоне: `bg %1` (статус меняется на `Running &`).
- Завершение: `kill %1` или `kill <PID>`.

11. Эксперимент с сигналом SIGHUP (сравнение обычного запуска и nohup):
- При обычном запуске в фоне `./script32 &` после закрытия SSH-сессии (`exit`) оболочка bash рассылает сигнал `SIGHUP` всем процессам в своей таблице заданий. Процесс `script32` перехватывает SIGHUP по умолчанию и завершается, запись в лог прекращается.
- При запуске через `nohup ./script32 >/dev/null 2>&1 &` утилита `nohup` блокирует перехват сигнала SIGHUP. После закрытия SSH-сессии процесс продолжает выполняться и непрерывно дописывать строки в `script32.log`.

12. Изменение PPID процесса с nohup:
Во время работы в сессии PPID процесса `script32` был равен PID оболочки bash. После закрытия SSH-сессии процесс bash завершился. Оставшийся без родителя фоновый процесс («сирота») автоматически переподчиняется («усыновляется») корневому процессу системы `systemd` (PID 1) или системному subreaper'у сессии. Поэтому поле PPID меняется на 1.

---

### Часть 6. Доработка скрипта инвентаризации (`script_passport_v3.sh`)

На базе скрипта второй лабораторной работы разработан `script_passport_v3.sh`.
В код внедрен рефакторинг с разделением на функции:
- `check_privileges` — проверка прав root или рабочего sudo для участников административных групп (`sudo`/`wheel`) с открытой валидацией пароля через `sudo -v` (при отсутствии привилегий скрипт выводит ошибку и завершается с кодом 2);
- `check_tool` — проверка наличия требуемых утилит (включая проверку пакета `lastlog2` / `lastlog`) с рекомендацией пакета для установки;
- `write_section` — унифицированный вывод заголовка и содержимого секции в отчет;
- `log_run` — фиксация даты запуска, версии формата v3, пути к файлу и пользователя;
- `usage` — справка по ключу `-h` / `--help`;
- `die` — форматированный вывод ошибки в stderr и немедленный выход;
- `cleanup` — удаление каталога временных файлов `PASSPORT/tmp` по сигналу trap (`EXIT INT TERM`).

Добавлены 5 разделов безопасности:
1. **Аудит пользователей** (имя, UID, группы, дата последней смены пароля из `chage -l`, дата последнего входа из `lastlog`).
2. **Параметры безопасности sshd** (эффективные параметры из `sshd -T` с определением, задан ли параметр явно в файлах конфигурации или используется системное значение по умолчанию).
3. **Топ-5 процессов по памяти** (PID, PPID, USER, %MEM, CMD).
4. **Проверка подозрительных учетных записей** (поиск скрытых пользователей с UID 0 кроме root и пользователей с пустым паролем в `/etc/shadow`).
5. **Файлы с битом SUID** (поиск исполняемых файлов с атрибутом 4000 в `/usr/bin` и `/usr/sbin`).

Листинг `script_passport_v3.sh`:
```bash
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
```

Результаты троекратной проверки скрипта:
1. **Под root:**
   ```text
   # ./script_passport_v3.sh
   Отчёт успешно сформирован: PASSPORT/inventory.txt
   # echo $?
   0
   ```
2. **Под пользователем с sudo (`dvd-1`):**
   ```text
   $ ./script_passport_v3.sh ~/custom_report.txt
   Запуск от пользователя dvd-1. Проверка прав sudo...
   [sudo] password for dvd-1: 
   Отчёт успешно сформирован: /home/dvd-1/custom_report.txt
   $ echo $?
   0
   ```
3. **Под непривилегированным пользователем без sudo (`u1`):**
   ```text
   $ ./script_passport_v3.sh
   Ошибка: Недостаточно прав для запуска. Пользователь u1 не состоит в группе sudo и не является root.
   $ echo $?
   2
   ```

Сгенерированный отчёт `PASSPORT/inventory.txt`:
```text
=== Информация о хосте ===
Дата: Tue Nov 10 21:16:19 UTC 2026
Хост: debian-vm
Режим запуска: root
=== Информация о пользователях ===
root
root     pts/1        2026-11-10 18:46 (10.21.223.1)
=== Информация о каталоге ===
/root/lab_03
DATA
PASSPORT
script31
script32
script_passport_v3.sh
=== Ядро и разрядность ===
Linux debian-vm 6.1.0-53-amd64 #1 SMP PREEMPT_DYNAMIC Debian 6.1.187-1 (2026-09-07) x86_64 GNU/Linux
=== Версия ОС ===
PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"
NAME="Debian GNU/Linux"
VERSION_ID="12"
VERSION="12 (bookworm)"
VERSION_CODENAME=bookworm
ID=debian
HOME_URL="https://www.debian.org/"
SUPPORT_URL="https://www.debian.org/support"
BUG_REPORT_URL="https://bugs.debian.org/"
=== Процессор ===
Модель: AMD Ryzen 9 8940HX with Radeon Graphics
Частота: 2.0GHz
Логические ядра: 1
Кэш:
  L1d cache:                               64 KiB (1 instance)
  L1i cache:                               64 KiB (1 instance)
  L2 cache:                                512 KiB (1 instance)
  L3 cache:                                16 MiB (1 instance)
=== Физическая память ===
MemTotal:         839948 kB
=== Материнская плата и BIOS ===
Плата: Incus
BIOS версия: unknown
BIOS дата: 02/02/2022
=== Устройства PCI ===
00:00.0 Host bridge: Intel Corporation 82G33/G31/P35/P31 Express DRAM Controller
00:01.0 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
...
05:00.0 Ethernet controller: Red Hat, Inc. Virtio 1.0 network device (rev 01)
=== Аудит пользователей ===
Имя       UID    Группы              Смена пароля Последний вход
----------------------------------------------------------------------------------------
root         0      root                      Nov 10, 2026     Nov 10 21:10:14 +0000 2026
nobody       65534  nogroup                   Oct 14, 2026     Никогда
djun         1000   djun,sudo,users           Nov 10, 2026     Никогда
u1           1001   u1,project                Nov 10, 2026     Никогда
u2           1002   u2,project                Nov 10, 2026     Никогда
u3           1003   u3                        Nov 10, 2026     Никогда
u4           1004   u4,task33                 Nov 10, 2026     Никогда
u5           1005   u5,task33                 Nov 10, 2026     Никогда
u6           1006   u6                        Nov 10, 2026     Никогда
u7           1007   u7                        Nov 10, 2026     Никогда
u8           1008   u8                        Nov 10, 2026     Никогда
u9           1009   u9                        Nov 10, 2026     Никогда
u10          1010   u10                       Nov 10, 2026     Никогда
dvd-1        1011   dvd-1,sudo                Nov 10, 2026     Nov 10 21:10:14 +0000 2026
=== Параметры безопасности sshd ===
Параметр          Значение Источник
-----------------------------------------------------------------------
permitrootlogin           no              [Задан явно в конфигурации]
port                      22              [По умолчанию]
logingracetime            30              [Задан явно в конфигурации]
maxauthtries              2               [Задан явно в конфигурации]
passwordauthentication    no              [Задан явно в конфигурации]
pubkeyauthentication      yes             [Задан явно в конфигурации]
=== Топ-5 процессов по памяти ===
    PID    PPID USER     %MEM CMD
    218       1 root      5.7 /lib/systemd/systemd-journald
    324       1 root      3.1 /run/incus_agent/incus-agent
      1       0 root      1.4 /sbin/init
    312       1 systemd+  1.3 /lib/systemd/systemd-resolved
    609       1 root      1.3 sshd: root@pts/1
=== Проверка подозрительных учётных записей ===
Подозрительных учётных записей не обнаружено (нет скрытых UID 0 и пустых паролей).
=== Файлы с битом SUID (/usr/bin, /usr/sbin) ===
-rwsr-xr-x root root /usr/bin/chfn
-rwsr-xr-x root root /usr/bin/chsh
-rwsr-xr-x root root /usr/bin/gpasswd
-rwsr-xr-x root root /usr/bin/mount
-rwsr-xr-x root root /usr/bin/newgrp
-rwsr-xr-x root root /usr/bin/passwd
-rwsr-xr-x root root /usr/bin/pkexec
-rwsr-xr-x root root /usr/bin/su
-rwsr-xr-x root root /usr/bin/sudo
-rwsr-xr-x root root /usr/bin/umount
```

Содержимое журнала `PASSPORT/log/report.log`:
```text
[2026-11-10 21:15:20] Версия формата отчёта: v3 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (root)
[2026-11-10 21:15:51] Версия формата отчёта: v3 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (sudo (пользователь root))
[2026-11-10 21:16:20] Версия формата отчёта: v3 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (root)
```

---

## Ответы на контрольные вопросы

**1. Зачем при создании SSH-ключа предлагается задать парольную фразу и от какой угрозы она защищает?**  
Парольная фраза (passphrase) используется в качестве ключа шифрования для симметричного шифрования закрытого ключа (private key) на диске локального компьютера (по умолчанию алгоритмом AES-256). Она защищает закрытый ключ от компрометации в случае кражи файла (например, при физическом доступе к диску, краже резервной копии, заражении хоста вредоносным ПО или случайной утечке файла ключа в публичный репозиторий). Без знания парольной фразы злоумышленник не сможет воспользоваться закрытым ключом для аутентификации на серверах.

**2. Зачем при первом подключении по SSH клиент показывает отпечаток ключа сервера и просит подтвердить его? Что произойдёт, если отпечаток изменится?**  
Отпечаток (fingerprint) открытого ключа хоста позволяет клиенту удостовериться, что соединение устанавливается именно с целевым доверенным сервером, а не с перехватчиком трафика. Это защищает от атаки типа «человек посередине» (Man-in-the-Middle, MitM).  
После первого подтверждения ключ сервера сохраняется в файле `~/.ssh/known_hosts`. Если при последующем подключении отпечаток сервера изменится, SSH-клиент заблокирует соединение, выдаст предупреждение `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` и откажется передавать учетные данные, предотвращая потенциальный перехват сессии.

**3. Если у двух пользователей одинаковые пароли, можно ли понять это по `/etc/shadow`? Почему?**  
Нет, понять это по файлу `/etc/shadow` невозможно. При формировании хеша пароля операционная система генерирует случайную последовательность символов — «соль» (salt), которая добавляется к паролю перед вычислением хеш-функции. Даже если исходные пароли абсолютно одинаковы, из-за разных солей результирующие хеш-строки будут полностью различаться. Это также защищает базу паролей от взлома по предварительно рассчитанным таблицам (rainbow tables).

**4. Таблица атрибутов прав доступа:**

| Атрибут | Сокращение | Значение для файла | Значение для каталога |
|:---|:---:|:---|:---|
| Чтение | `r` (4) | Разрешает просмотр содержимого файла | Разрешает чтение списка имен файлов в каталоге (`ls`) |
| Запись | `w` (2) | Разрешает модификацию содержимого файла | Разрешает создание, удаление и переименование файлов в каталоге (в связке с `x`) |
| Выполнение | `x` (1) | Разрешает запуск файла как исполняемой программы | Разрешает проход через каталог (`cd`), доступ к метаданным и обращение к файлам внутри |
| SUID (Set User ID) | `suid` (4000) | Программа запускается с правами владельца файла, а не запустившего пользователя | В Linux на каталогах игнорируется |
| SGID (Set Group ID) | `sgid` (2000) | Программа запускается с правами группы-владельца файла | Вновь создаваемые файлы и подкаталоги наследуют группу каталога, а не основную группу пользователя |
| Sticky bit | `sticky` (1000) | Исторически кэшировал образ в swap; сейчас ядром Linux на обычных файлах игнорируется | Запрещает удаление и переименование файлов всем, кроме их владельца, владельца каталога и root |

**5. Почему для удаления файла нужны права на каталог, а не на файл? Какие изменения вносит установка sticky bit на каталог?**  
Каталог в файловой системе Linux представляет собой специальный файл, хранящий таблицу соответствия имен файлов их номерам индексных дескрипторов (inode). Удаление файла — это операция изменения содержимого каталога (удаление связки «имя - inode» и декремент счетчика жестких ссылок). Поэтому для удаления файла требуются права на запись (`w`) и исполнение (`x`) именно на родительский каталог. Права на сам удаляемый файл при этом не проверяются.  
Установка sticky-бита (`chmod +t`) на каталог изменяет это правило: право на удаление или переименование файла внутри каталога получает только владелец самого файла, владелец каталога или суперпользователь root, даже если для остальных пользователей на каталог открыты полные права на запись (как в `/tmp`).

**6. Команда setfacl для выдачи полных прав без смены владельца и групп. Решение задания 3 Части 3 с помощью ACL:**  
- Команда для выдачи полных прав пользователю `user1` на файл `file.txt`:
  ```bash
  setfacl -m u:user1:rwx file.txt
  ```
- Решение задания 3 Части 3 с помощью ACL:  
  Каталог `/DATA/sec2` создается с владельцем `u1`, а остальные пользователи изолируются классическими правами:
  ```bash
  chown u1:u1 /DATA/sec2
  chmod 700 /DATA/sec2
  ```
  Затем с помощью ACL точечно выдаются права на чтение и вход пользователям `u4` и `u5` без создания промежуточных групп:
  ```bash
  setfacl -m u:u4:rx /DATA/sec2
  setfacl -m u:u5:rx /DATA/sec2
  setfacl -d -m u:u4:r /DATA/sec2
  setfacl -d -m u:u5:r /DATA/sec2
  ```

**7. Чем различаются `su`, `su -` и `sudo`? Почему в Debian для повседневной работы рекомендуют sudo, а не пароль root?**  
- `su <user>` переключает текущего пользователя на целевого, запрашивая пароль *целевого* пользователя. При этом в сессии сохраняется большинство переменных окружения исходного пользователя (включая `$HOME`, пути и часть настроек).
- `su - <user>` (или `su -l`) запускает полноценный login shell целевого пользователя, переходит в его домашний каталог и загружает чистое системное окружение. Требует пароль *целевого* пользователя.
- `sudo <command>` выполняет конкретную команду с правами суперпользователя (или другого пользователя), запрашивая пароль *вызывающего* пользователя.
Преимущества `sudo` в Debian:
1. **Безопасность учетных записей:** Пароль root не нужно сообщать администраторам, достаточно выдать права через `/etc/sudoers`.
2. **Аудит и подотчетность:** Каждое действие через sudo логируется в системный журнал (`journalctl`, `/var/log/auth.log`) с указанием конкретного имени пользователя, запустившего команду.
3. **Принцип наименьших привилегий:** С помощью правил в `/etc/sudoers.d/` можно гибко делегировать доступ только к определенным утилитам без передачи бесконтрольного интерактивного шелла root.

**8. Удалось ли обойти ограничение sudo из Части 5? Почему правила с подстановочными знаками в sudoers считаются опасными?**  
В Части 5 правило имело вид:
`u1 ALL=(root) /usr/bin/passwd [A-Za-z0-9]*, !/usr/bin/passwd root, !/usr/bin/passwd ""`  
Попытки обойти запрет на смену пароля root через относительные пути (`sudo passwd ./root`) или опции (`sudo passwd -u root`) были заблокированы, поскольку символы `.` и `-` не подходят под регулярное выражение `[A-Za-z0-9]*`.  
Правила с подстановочными знаками (wildcards, например `*`) в sudoers крайне опасны по следующим причинам:
1. Знак `*` в синтаксисе sudoers соответствует *любой строке, включая пробелы и флаги аргументов*. Если написать `/usr/bin/passwd *`, то пользователь сможет выполнить `sudo passwd -d root` (удалить пароль root) или `sudo passwd --root /mnt root`.
2. Многие бинарные утилиты имеют аргументы для побега в шелл (shell escapes), вызова внешних редакторов, скриптов или загрузки динамических библиотек. Использование масок параметров часто позволяет внедрить ключи для обхода ограничений.

**9. Чем отличается SIGTERM от SIGKILL? Какой из них процесс может перехватить?**  
- **SIGTERM (сигнал 15)** — стандартный сигнал завершения программы. Он доставляется процессу ядром, и процесс *может его перехватить*, проигнорировать или обработать в функции-обработчике (signal handler), чтобы корректно закрыть сетевые сокеты, сбросить буферы файлов на диск и освободить ресурсы.
- **SIGKILL (сигнал 9)** — безусловный сигнал принудительного уничтожения процесса. Он обрабатывается непосредственно планировщиком ядра Linux и *не доходит до контекста самого процесса*. Процесс не может ни перехватить, ни заблокировать, ни проигнорировать SIGKILL — ядро немедленно освобождает память и дескрипторы процесса.

**10. Что происходит с процессом, запущенным через `&`, при закрытии SSH-сессии, и почему nohup меняет это поведение? Почему у процесса с nohup PPID после этого стал другим?**  
- При обычном запуске команды в фоне через `&` процесс остается привязанным к текущей сессии командного интерпретатора (bash). При обрыве связи или выходе из SSH-сессии псевдотерминал закрывается, и процесс оболочки посылает сигнал `SIGHUP` (Hangup) всем процессам из своей таблицы заданий. По умолчанию реакцией на SIGHUP является немедленное завершение работы процесса.
- Утилита `nohup` (No Hang Up) при запуске подменяет обработчик сигнала SIGHUP на `SIG_IGN` (игнорирование). Поэтому при закрытии терминала сигнал не приводит к завершению процесса.
- Изменение PPID: родительский процесс оболочки bash завершает свою работу. В операционной системе Linux процесс не может существовать без родителя. Осиротевший процесс («сирота») автоматически переподчиняется («усыновляется») корневому процессу пространства имен PID — `systemd` (PID 1) или системному subreaper'у пользовательской сессии, поэтому поле PPID принимает значение 1.

**11. Что такое зомби-процесс? Можно ли его убить командой `kill -9` и почему?**  
Зомби-процесс (состояние `Z` в таблице процессов) — это процесс, который уже завершил свое выполнение (вызвал `exit()`), освободил всю занимаемую память, стек и файловые дескрипторы, но запись о котором все еще удерживается в таблице процессов ядра. Это состояние сохраняется до тех пор, пока родительский процесс не вызовет функцию `wait()` или `waitpid()` для считывания кода возврата потомка.  
Убить зомби-процесс командой `kill -9` **невозможно**, так как зомби уже мертв — у него нет кода и памяти в адресном пространстве, и ему некуда доставить сигнал. Чтобы удалить зомби из таблицы процессов, необходимо либо послать сигнал `SIGCHLD` его родительскому процессу, чтобы заставить его вызвать `wait()`, либо завершить родительский процесс (тогда зомби перейдет к `systemd`, который сразу же выполнит `wait()` и очистит запись).

**12. Чем отличается вывод `sshd -T` от строк, найденных в `sshd_config` через grep? Приведите пример параметра, у которого они различаются.**  
- Поиск через `grep` по файлу `/etc/ssh/sshd_config` показывает только текстовые строки, явно записанные в конкретном файле. Он не учитывает файлы во вложенных каталогах (`/etc/ssh/sshd_config.d/*.conf`), порядок применения параметров (в OpenSSH действует первое найденное значение) и не видит параметры, которые не прописаны в файле вовсе.
- Команда `sshd -T` запускает валидатор демона sshd и выводит *фактическую эффективную конфигурацию* в нормализованном виде с учетом всех директив `Include`, переопределений и встроенных значений по умолчанию для всех не указанных параметров.  
- *Пример:* параметр `port`. В конфигурационном файле строка `Port 22` закомментирована по умолчанию (`#Port 22`), поэтому `grep "^Port" /etc/ssh/sshd_config` ничего не выведет. В то же время `sshd -T | grep "^port "` покажет фактическое рабочее значение `port 22`.

**13. Какой риск возникает, если владельцем исполняемого файла будет root и на этот файл будет установлен suid?**  
Бит SUID на файле с владельцем root заставляет операционную систему запускать этот бинарный файл с полными правами суперпользователя (EUID = 0), независимо от того, какой непривилегированный пользователь его вызвал.  
Если в такой программе есть уязвимость (переполнение буфера, format string, некорректная обработка переменных окружения `PATH`/`LD_PRELOAD`), либо если эта программа позволяет взаимодействовать с файловой системой или вызывать шелл (как редакторы `nano`, `vi`, утилиты `find`, `less`, `awk`, `python`), любой непривилегированный пользователь системы мгновенно получает возможность повысить свои привилегии до root (Local Privilege Escalation) и получить полный контроль над всей операционной системой.
