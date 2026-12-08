# Лабораторная работа №5
### Основы контейнеризации в Linux: Docker

**Студент:** Джунгуров Давид Владимирович  
**Группа:** К3121  
**ОС / Стенд:** Debian 12 (bookworm) в виртуальной машине Incus  

---

## Цель работы

Получить практические навыки работы с Docker: установить Docker Engine, запускать контейнеры и управлять ими, понять различие образа и контейнера, собрать собственный образ из `Dockerfile`, подключить к контейнерам хранилище и сеть, развернуть связку WordPress + MySQL. Завершить сквозной проект курса: доработать скрипт инвентаризации (`script_passport_v5.sh`) так, чтобы он обнаруживал Docker и описывал его состояние.

---

## Ход работы

### Часть 1. Установка и проверка Docker

1. Предварительно увеличил ресурсы виртуальной машины `debian-vm` (до 3.7 GiB RAM, 2 vCPU, диск 20 ГБ) и сделал снимок состояния ВМ `before-lab5`.
2. Подключился к ВМ по SSH (`vm-ssh.sh` / `ssh dvd-1@10.21.223.10`).
3. Установил Docker Engine из официального репозитория Docker для Debian (`https://download.docker.com/linux/debian`):

```bash
apt-get update
apt-get install -y ca-certificates curl psmisc
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

4. Проверил состояние службы `docker`:

```text
$ systemctl status docker --no-pager
● docker.service - Docker Application Container Engine
     Loaded: loaded (/lib/systemd/system/docker.service; enabled; preset: enabled)
     Active: active (running) since Tue 2026-12-08 21:59:56 UTC; 345ms ago
TriggeredBy: ● docker.socket
       Docs: https://docs.docker.com
   Main PID: 6595 (dockerd)
      Tasks: 9
     Memory: 31.9M
        CPU: 631ms
     CGroup: /system.slice/docker.service
             └─6595 /usr/bin/dockerd -H fd:// --containerd=/run/containerd/containerd.sock
```

5. Проверил работу Docker запуском тестового контейнера `hello-world`:

```text
$ docker run hello-world
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
4f55086f7dd0: Pull complete 
d5e71e642bf5: Download complete 
Digest: sha256:1e4c05b897a751332ce85c7e9449da2d93514ea2dea6dbb0e2753c9e949b2bfa
Status: Downloaded newer image for hello-world:latest

Hello from Docker!
This message shows that your installation appears to be working correctly.

To generate this message, Docker took the following steps:
 1. The Docker client contacted the Docker daemon.
 2. The Docker daemon pulled the "hello-world" image from the Docker Hub.
    (amd64)
 3. The Docker daemon created a new container from that image which runs the
    executable that produces the output you are currently reading.
 4. The Docker daemon streamed that output to the Docker client, which sent it
    to your terminal.
```

6. Вывел версию клиента и сервера (`docker version`) и сводную информацию (`docker system info`):

```text
$ docker version
Client: Docker Engine - Community
 Version:           29.10.1
 API version:       1.57
 Go version:        go1.27.4
 Git commit:        c48360f
 Built:             Tue Nov 24 19:44:25 2026
 OS/Arch:           linux/amd64
 Context:           default

Server: Docker Engine - Community
 Engine:
  Version:          29.10.1
  API version:      1.57 (minimum version 1.40)
  Go version:       go1.27.4
  Git commit:       54cd494
  Built:            Tue Nov 24 19:44:43 2026
  OS/Arch:          linux/amd64
  Experimental:     false
 containerd:
  Version:          v2.4.2
  GitCommit:        b7a25261e029d68978bbf290df0a62fc819b3c51
 runc:
  Version:          1.5.3
  GitCommit:        v1.5.3-0-g46365c62
 docker-init:
  Version:          0.19.0
  GitCommit:        de40ad0

$ docker system info
Client: Docker Engine - Community
 Version:    29.10.1
...
Server:
 Containers: 1
  Running: 0
  Paused: 0
  Stopped: 1
 Images: 1
 Server Version: 29.10.1
 Storage Driver: overlayfs
  driver-type: io.containerd.snapshotter.v1
 Logging Driver: json-file
 Cgroup Driver: systemd
 Cgroup Version: 2
...
 Kernel Version: 6.1.0-53-amd64
 Operating System: Debian GNU/Linux 12 (bookworm)
 Architecture: x86_64
 CPUs: 2
 Total Memory: 3.75GiB
 Name: debian-vm
 Docker Root Dir: /var/lib/docker
```

Ключевые параметры: версия Docker Engine — `29.10.1`, драйвер хранения — `overlayfs`, образов — `1`, контейнеров — `1` (остановленный `hello-world`).

---

### Часть 2. Первые контейнеры

1. Скачал образы `nginx` и `ubuntu` и просмотрел список образов (`docker images`):

```text
$ docker pull nginx && docker pull ubuntu
$ docker images
IMAGE                ID             DISK USAGE   CONTENT SIZE   EXTRA
hello-world:latest   1e4c05b897a7       25.9kB         9.49kB    U   
nginx:latest         6a3df739b631        243MB         66.8MB        
ubuntu:latest        a8417def3fc3        163MB         45.9MB        
```

2. Создал контейнер `web1` (`docker create --name web1 nginx`), проверил состояния `Created`, `Up` (после `docker start web1`) и `Exited` (после `docker stop web1`):

```text
$ docker create --name web1 nginx
fcdc0742426d063a7aafea6ec62cac0fe71007e919ef21f43e738d61e912901c

$ docker ps
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES

$ docker ps -a
CONTAINER ID   IMAGE         COMMAND                  CREATED                  STATUS                      PORTS     NAMES
fcdc0742426d   nginx         "/docker-entrypoint.…"   Less than a second ago   Created                               web1
52f2c0d2ca2e   hello-world   "/hello"                 24 seconds ago           Exited (0) 23 seconds ago             condescending_mendel

$ docker start web1 && docker ps
CONTAINER ID   IMAGE     COMMAND                  CREATED        STATUS                  PORTS     NAMES
fcdc0742426d   nginx     "/docker-entrypoint.…"   1 second ago   Up Less than a second   80/tcp    web1

$ docker stop web1 && docker ps -a
CONTAINER ID   IMAGE         COMMAND                  CREATED          STATUS                              PORTS     NAMES
fcdc0742426d   nginx         "/docker-entrypoint.…"   1 second ago     Exited (0) Less than a second ago             web1
52f2c0d2ca2e   hello-world   "/hello"                 25 seconds ago   Exited (0) 24 seconds ago                     condescending_mendel
```

3. Запустил контейнеры в разных режимах:
- в фоне (`web2`): `docker run -d --name web2 nginx`
- интерактивно (`u1`): `docker run -it --name u1 ubuntu bash` (выполнил команду и вышел через `exit`)
- одноразово: `docker run --rm ubuntu echo "Hello, Docker!"` (вывел `Hello, Docker!` и сразу удалился)
- с ограничением ресурсов (`web3`): `docker run -d --name web3 --memory=256m --cpus=0.5 nginx`

```text
$ docker ps -a
CONTAINER ID   IMAGE         COMMAND                  CREATED          STATUS                      PORTS     NAMES
96c8e124af81   nginx         "/docker-entrypoint.…"   1 second ago     Up Less than a second       80/tcp    web3
12965aa351e6   ubuntu        "bash -c 'cat /etc/o…"   2 seconds ago    Exited (0) 1 second ago               u1
7eb1e354d73a   nginx         "/docker-entrypoint.…"   2 seconds ago    Up 1 second                 80/tcp    web2
fcdc0742426d   nginx         "/docker-entrypoint.…"   3 seconds ago    Exited (0) 2 seconds ago              web1
52f2c0d2ca2e   hello-world   "/hello"                 27 seconds ago   Exited (0) 26 seconds ago             condescending_mendel
```

4. Изучил логи, процессы и пространства имён контейнера `web2`:

```text
$ docker logs web2
/docker-entrypoint.sh: /docker-entrypoint.d/ is not empty, will attempt to perform configuration
...
2026/12/08 22:00:24 [notice] 1#1: using the "epoll" event method
2026/12/08 22:00:24 [notice] 1#1: nginx/1.31.10
2026/12/08 22:00:24 [notice] 1#1: start worker processes
2026/12/08 22:00:24 [notice] 1#1: start worker process 29
2026/12/08 22:00:24 [notice] 1#1: start worker process 30

$ docker top web2
UID                 PID                 PPID                C                   STIME               TTY                 TIME                CMD
root                7234                7207                2                   22:00               ?                   00:00:00            nginx: master process nginx -g daemon off;
sshd                7273                7234                0                   22:00               ?                   00:00:00            nginx: worker process
sshd                7274                7234                0                   22:00               ?                   00:00:00            nginx: worker process

$ ps -ef | grep '[n]ginx'
root        7234    7207  2 22:00 ?        00:00:00 nginx: master process nginx -g daemon off;
sshd        7273    7234  0 22:00 ?        00:00:00 nginx: worker process
sshd        7274    7234  0 22:00 ?        00:00:00 nginx: worker process
root        7477    7454  4 22:00 ?        00:00:00 nginx: master process nginx -g daemon off;
sshd        7521    7477  0 22:00 ?        00:00:00 nginx: worker process
sshd        7522    7477  0 22:00 ?        00:00:00 nginx: worker process

$ PID=$(docker inspect -f '{{.State.Pid}}' web2)
$ echo "$PID"
7234

$ grep NSpid /proc/7234/status
NSpid:	7234	1

$ pstree -sp 7234
systemd(1)───containerd-shim(7207)───nginx(7234)─┬─nginx(7273)
                                                 └─nginx(7274)
```

Один и тот же процесс `nginx: master process` имеет PID `7234` в корневом пространстве имён PID хоста и PID `1` внутри изолированного PID-пространства имён контейнера (это видно в `NSpid: 7234 1`). На хосте он виден, так как контейнер — это обычный процесс общего ядра Linux, запущенный под `containerd-shim`.

5. Выполнил команды внутри работающего контейнера `web2`:

```text
$ docker exec web2 ls /
bin
boot
dev
docker-entrypoint.d
docker-entrypoint.sh
etc
home
lib
lib64
media
mnt
opt
proc
root
run
sbin
srv
sys
tmp
usr
var

$ docker exec -it web2 bash -c "whoami && uname -a"
root
Linux 7eb1e354d73a 6.1.0-53-amd64 #1 SMP PREEMPT_DYNAMIC Debian 6.1.187-1 (2026-09-07) x86_64 GNU/Linux
```

6. Проверил статистику ресурсов (`docker stats --no-stream`) и ограничения `web3` (`docker inspect web3`):

```text
$ docker stats --no-stream
CONTAINER ID   NAME      CPU %     MEM USAGE / LIMIT    MEM %     NET I/O         BLOCK I/O     PIDS
96c8e124af81   web3      0.00%     3.371MiB / 256MiB    1.32%     1.09kB / 126B   0B / 12.3kB   3
7eb1e354d73a   web2      0.00%     3.426MiB / 3.75GiB   0.09%     2.16kB / 126B   0B / 12.3kB   3

$ docker inspect web3 | grep -E 'IPAddress|"Memory"|NanoCpus'
            "Memory": 268435456,
            "NanoCpus": 500000000,
                    "IPAddress": "172.17.0.3",
```

7. Проверил `hostname` (`debian-vm`) и список контейнеров (`docker ps -a`), удалил все контейнеры командой `docker rm -f $(docker ps -aq)`.

8. **Задание (однострочник с подтверждением):** запустил 3 контейнера (`t1`, `t2`, `t3`) и проверил однострочник во всех трёх сценариях:

```bash
read -rp "Type I AM SURE to delete all containers: " ans && if [ "$ans" = "I AM SURE" ]; then docker ps -aq | xargs -r docker rm -f; else echo "CANCELED"; fi
```

Проверка:

```text
# 1) Неверный ввод ("NOPE"):
Type I AM SURE to delete all containers: NOPE
CANCELED
$ docker ps -a
CONTAINER ID   IMAGE     COMMAND                  CREATED         STATUS         PORTS     NAMES
475eb430ad1c   nginx     "/docker-entrypoint.…"   7 seconds ago   Up 6 seconds   80/tcp    t3
f2666b4290c5   nginx     "/docker-entrypoint.…"   7 seconds ago   Up 7 seconds   80/tcp    t2
7e498ea70c3d   nginx     "/docker-entrypoint.…"   7 seconds ago   Up 7 seconds   80/tcp    t1

# 2) Верный ввод ("I AM SURE"):
Type I AM SURE to delete all containers: I AM SURE
475eb430ad1c
f2666b4290c5
7e498ea70c3d
$ docker ps -a
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES

# 3) Пустой список контейнеров + ввод "I AM SURE":
Type I AM SURE to delete all containers: I AM SURE
$ echo $?
0
```

Благодаря `xargs -r` (`--no-run-if-empty`) однострочник не запускает `docker rm -f` при пустом списке ID и завершается без ошибки.

---

### Часть 3. Образ и контейнер: commit и Dockerfile

1. Запустил контейнер `base` из `ubuntu` (`docker run -dit --name base ubuntu`), вошёл в него и установил `nano` (`apt-get update && apt-get install -y nano`).
2. Вывел изменения файловой системы контейнера относительно образа (`docker diff base`, первые 20 строк и поиск `/usr/bin/nano`):

```text
$ docker diff base | head -n 20
C /usr
C /usr/bin
A /usr/bin/editor
A /usr/bin/nano
A /usr/bin/pico
A /usr/bin/rnano
C /usr/share
C /usr/share/doc
A /usr/share/doc/nano
A /usr/share/doc/nano/changelog.Debian.gz
A /usr/share/doc/nano/copyright
A /usr/share/doc/nano/examples
C /usr/share/info
A /usr/share/info/nano.info.gz
C /usr/share/lintian
C /usr/share/lintian/overrides
A /usr/share/lintian/overrides/nano
A /usr/share/nano
A /usr/share/nano/markdown.nanorc
A /usr/share/nano/ruby.nanorc
```

Обозначения в `docker diff`: `A` (Added) — файл или каталог добавлен; `C` (Changed) — каталог или файл изменён; `D` (Deleted) — объект удалён в верхнем слое контейнера.

3. Проверил наличие `nano` в новом контейнере из исходного образа `ubuntu`:

```text
$ docker run --rm ubuntu which nano
$ echo $?
1
```

Исходный образ `ubuntu` **не изменился**, так как слои образа доступны только для чтения, а установка `nano` произошла только в изменяемом слое контейнера `base`.

4–6. Зафиксировал состояние контейнера `base` в образ `my_ubuntu_nano` (`docker commit base my_ubuntu_nano`), убедился, что `nano` работает даже после удаления `base`:

```text
$ docker commit base my_ubuntu_nano
sha256:e221f6b85f1b3d3a319cc53fdb4285101e42bf9be1b45cedf192c674ba6b3047

$ docker run --rm my_ubuntu_nano which nano
/usr/bin/nano

$ docker rm -f base
base

$ docker run --rm my_ubuntu_nano which nano
/usr/bin/nano
```

После удаления `base` утилита `nano` осталась доступной, потому что `docker commit` скопировал изменяемый слой контейнера в новый постоянный слой только для чтения внутри образа `my_ubuntu_nano`.

7–8. Создал каталог `/root/lab_05/my-ubuntu-build` и описал `Dockerfile`:

```dockerfile
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends nano iputils-ping && rm -rf /var/lib/apt/lists/*
CMD ["/bin/bash"]
```

Собрал образ и проверил работу `nano` и `ping`:

```text
$ docker build -t my-ubuntu:1.0 .
...
#6 naming to docker.io/library/my-ubuntu:1.0 done

$ docker run --rm my-ubuntu:1.0 bash -c "which nano && nano --version | head -n 1 && ping -c 1 127.0.0.1"
/usr/bin/nano
 GNU nano, version 7.2
PING 127.0.0.1 (127.0.0.1) 56(84) bytes of data.
64 bytes from 127.0.0.1: icmp_seq=1 ttl=64 time=0.033 ms
```

9. Сравнил размеры (`docker images`) и историю слоёв (`docker image history`) обоих образов:

```text
$ docker images
IMAGE                   ID             DISK USAGE   CONTENT SIZE   EXTRA
hello-world:latest      1e4c05b897a7       25.9kB         9.49kB        
my-ubuntu:1.0           e517570bb4c7        119MB         30.1MB        
my_ubuntu_nano:latest   e221f6b85f1b        239MB           75MB        
nginx:latest            6a3df739b631        243MB         66.8MB        
ubuntu:latest           a8417def3fc3        163MB         45.9MB        

$ docker image history my_ubuntu_nano
IMAGE          CREATED          CREATED BY                                      SIZE      COMMENT
e221f6b85f1b   16 seconds ago   /bin/bash                                       46.8MB    
a8417def3fc3   2 weeks ago      umoci raw add-layer --image /home/buildd/roc…   12.3kB    Add rock control metadata
...

$ docker image history my-ubuntu:1.0
IMAGE          CREATED         CREATED BY                                      SIZE      COMMENT
e517570bb4c7   2 seconds ago   CMD ["/bin/bash"]                               0B        buildkit.dockerfile.v0
<missing>      2 seconds ago   RUN /bin/sh -c apt-get update && apt-get ins…   1.33MB    buildkit.dockerfile.v0
<missing>      2 weeks ago     /bin/sh -c #(nop)  CMD ["/bin/bash"]            0B        
<missing>      2 weeks ago     /bin/sh -c #(nop) ADD file:99999b0090aa60eb3…   87.7MB    
...
```

Различия: `my_ubuntu_nano` заметно больше (`239MB`, верхний слой `46.8MB` из-за сохранённых кешей `apt` и метаданных), а в истории слоёв видна только команда `/bin/bash` без истории выполненных действий. У `my-ubuntu:1.0` (`119MB`, слой с `nano` + `iputils-ping` всего `1.33MB`) в `CREATED BY` полностью зафиксированы инструкции сборки из `Dockerfile` с пометкой `buildkit.dockerfile.v0`.

10. Удалил образ `my_ubuntu_nano` (`docker rmi my_ubuntu_nano`), оставив `my-ubuntu:1.0` для Части 4.

---

### Часть 4. Данные и сеть

1. **Bind mount:** создал каталог `/tmp/realdir` с файлом и подключил его к контейнеру `d1`:

```text
$ mkdir -p /tmp/realdir && echo "hello from host" > /tmp/realdir/host_file.txt
$ docker run -d --name d1 -v /tmp/realdir:/app ubuntu sleep infinity
$ docker exec d1 cat /app/host_file.txt
hello from host
$ docker exec d1 bash -c "echo 'hello from container' > /app/container_file.txt"
$ cat /tmp/realdir/container_file.txt
hello from container
```

2. **Именованный том:** создал том `my_data`, записал файл в контейнере `d2`, удалил `d2` и проверил сохранность данных в новом контейнере:

```text
$ docker volume create my_data
$ docker run -d --name d2 -v my_data:/data ubuntu sleep infinity
$ docker exec d2 bash -c "echo 'persistent volume data' > /data/vfile.txt"
$ docker rm -f d2
$ docker run --rm -v my_data:/data ubuntu cat /data/vfile.txt
persistent volume data

$ docker volume ls
DRIVER    VOLUME NAME
local     my_data

$ docker volume inspect my_data
[
    {
        "CreatedAt": "2026-12-08T22:01:24Z",
        "Driver": "local",
        "Labels": null,
        "Mountpoint": "/var/lib/docker/volumes/my_data/_data",
        "Name": "my_data",
        "Options": null,
        "Scope": "local"
    }
]
```

3. **Копирование `docker cp`:**

```text
$ echo "copied via docker cp" > /tmp/cp_test.txt
$ docker cp /tmp/cp_test.txt d1:/tmp/cp_in_container.txt
$ docker exec d1 cat /tmp/cp_in_container.txt
copied via docker cp
$ docker cp d1:/tmp/cp_in_container.txt /tmp/cp_back.txt
$ cat /tmp/cp_back.txt
copied via docker cp
```

4. **Публикация порта:**

```text
$ docker run -d --name web -p 8080:80 nginx
$ curl -sI http://localhost:8080 | head -n 5
HTTP/1.1 200 OK
Server: nginx/1.31.10
Date: Tue, 08 Dec 2026 22:01:27 GMT
Content-Type: text/html
Content-Length: 896

$ ss -ltnp | grep :8080
LISTEN 0      4096         0.0.0.0:8080      0.0.0.0:*    users:(("docker-proxy",pid=9671,fd=8))   
LISTEN 0      4096            [::]:8080         [::]:*    users:(("docker-proxy",pid=9677,fd=8))   

$ docker stop web && docker rm web
```

5. **Пользовательская сеть и встроенный DNS:**

```text
$ docker network create my_network
$ docker run -dit --name u1 --network my_network my-ubuntu:1.0
$ docker run -dit --name u2 --network my_network my-ubuntu:1.0
$ docker exec u1 ping -c 2 u2
PING u2 (172.18.0.3) 56(84) bytes of data.
64 bytes from u2.my_network (172.18.0.3): icmp_seq=1 ttl=64 time=0.062 ms
64 bytes from u2.my_network (172.18.0.3): icmp_seq=2 ttl=64 time=0.035 ms

$ docker network ls
NETWORK ID     NAME         DRIVER    SCOPE
5579c8494782   bridge       bridge    local
fb798c2d33ac   host         host      local
f91afcf3c4db   my_network   bridge    local
15e5b89e27a6   none         null      local

$ docker network inspect my_network
...
        "Config": [
            {
                "Subnet": "172.18.0.0/16",
                "Gateway": "172.18.0.1"
            }
        ]
...
        "Containers": {
            "4e124836944c...": { "Name": "u2", "IPv4Address": "172.18.0.3/16" },
            "b7ca5a7107c8...": { "Name": "u1", "IPv4Address": "172.18.0.2/16" }
        }
```

6. Удалил по именам созданные в этой части ресурсы (`docker rm -f d1 u1 u2`, `docker volume rm my_data`, `docker network rm my_network`).

---

### Часть 5. Практика: WordPress и MySQL

#### Блок А. Запуск с параметрами в командной строке

1–5. Скачал образы `mysql:8.0` и `wordpress:6.8-php8.3-apache`, создал сеть `wp_net`, каталоги `/wp/db_data` и `/wp/wp_data` и запустил контейнеры:

```bash
docker pull mysql:8.0
docker pull wordpress:6.8-php8.3-apache
docker network create wp_net
mkdir -p /wp/db_data /wp/wp_data

docker run -d --name wp_db \
  --network wp_net \
  -v /wp/db_data:/var/lib/mysql \
  -e MYSQL_ROOT_PASSWORD=RootPass123 \
  -e MYSQL_DATABASE=wordpress \
  -e MYSQL_USER=wp_user \
  -e MYSQL_PASSWORD=WpPass123 \
  mysql:8.0

docker run -d --name wp_web \
  --network wp_net \
  -p 8080:80 \
  -v /wp/wp_data:/var/www/html/wp-content \
  -e WORDPRESS_DB_HOST=wp_db \
  -e WORDPRESS_DB_NAME=wordpress \
  -e WORDPRESS_DB_USER=wp_user \
  -e WORDPRESS_DB_PASSWORD=WpPass123 \
  wordpress:6.8-php8.3-apache
```

Пояснение ключей:
- `-d` — запуск в фоновом режиме (detached);
- `--name` — явное имя контейнера (в сети `wp_net` оно также служит DNS-именем);
- `--network wp_net` — подключение к пользовательской bridge-сети с общим DNS;
- `-v <хост>:<контейнер>` — bind mount для постоянного хранения файлов БД и `wp-content`;
- `-p 8080:80` — публикация 80-го порта контейнера `wp_web` на порт 8080 хоста (у `wp_db` порта наружу нет);
- `-e КЛЮЧ=ЗНАЧЕНИЕ` — передача переменных окружения для инициализации MySQL и настройки подключения WordPress.

6–7. Проверка контейнеров, статистики и сайта (после установки WordPress и публикации тестовой записи `Lab 5 Docker Persistent Post`):

```text
$ docker ps
CONTAINER ID   IMAGE                         COMMAND                  CREATED          STATUS          PORTS                                     NAMES
4dba39d77e28   wordpress:6.8-php8.3-apache   "docker-entrypoint.s…"   18 seconds ago   Up 17 seconds   0.0.0.0:8080->80/tcp, [::]:8080->80/tcp   wp_web
ae949ca6eaaf   mysql:8.0                     "docker-entrypoint.s…"   19 seconds ago   Up 18 seconds   3306/tcp, 33060/tcp                       wp_db

$ docker stats --no-stream
CONTAINER ID   NAME      CPU %     MEM USAGE / LIMIT    MEM %     NET I/O           BLOCK I/O        PIDS
4dba39d77e28   wp_web    0.00%     68.44MiB / 3.75GiB   1.78%     37.9kB / 62.9kB   782kB / 83.1MB   7
ae949ca6eaaf   wp_db     0.49%     388.6MiB / 3.75GiB   10.12%    21.8kB / 17.6kB   16.1MB / 259MB   39

$ curl -sI http://10.21.223.10:8080 | head -n 6
HTTP/1.1 200 OK
Date: Tue, 08 Dec 2026 22:03:29 GMT
Server: Apache/2.4.65 (Debian)
X-Powered-By: PHP/8.3.28
Link: <http://localhost:8080/index.php?rest_route=/>; rel="https://api.w.org/"
Content-Type: text/html; charset=UTF-8

$ curl -s http://10.21.223.10:8080 | grep -oE "Lab5 WordPress Site|Lab 5 Docker Persistent Post" | sort -u
Lab 5 Docker Persistent Post
Lab5 WordPress Site
```

#### Блок Б. Пересоздание с ограничениями и файлами конфигурации

1–2. Сделал снимок ВМ `before-lab5-blockB`, удалил оба контейнера по именам (`docker rm -f wp_db wp_web`). Каталоги `/wp/db_data` и `/wp/wp_data` остались на диске.
3. Создал файлы `db.env` и `wp.env` (учебные пароли) и ограничил права доступа (`chmod 600`):

```text
$ cat /root/lab_05/db.env
MYSQL_ROOT_PASSWORD=RootPass123
MYSQL_DATABASE=wordpress
MYSQL_USER=wp_user
MYSQL_PASSWORD=WpPass123

$ cat /root/lab_05/wp.env
WORDPRESS_DB_HOST=wp_db
WORDPRESS_DB_NAME=wordpress
WORDPRESS_DB_USER=wp_user
WORDPRESS_DB_PASSWORD=WpPass123

$ ls -l /root/lab_05/db.env /root/lab_05/wp.env
-rw------- 1 root root 101 Dec  8 22:03 /root/lab_05/db.env
-rw------- 1 root root 110 Dec  8 22:03 /root/lab_05/wp.env
```

4. Пересоздал контейнеры с `--env-file`, лимитами ресурсов (`--memory=512m --cpus=0.5`) и политикой автозапуска (`--restart unless-stopped`):

```bash
docker run -d --name wp_db \
  --network wp_net \
  --restart unless-stopped \
  --memory=512m \
  --cpus=0.5 \
  --env-file /root/lab_05/db.env \
  -v /wp/db_data:/var/lib/mysql \
  mysql:8.0

docker run -d --name wp_web \
  --network wp_net \
  --restart unless-stopped \
  --memory=512m \
  --cpus=0.5 \
  --env-file /root/lab_05/wp.env \
  -p 8080:80 \
  -v /wp/wp_data:/var/www/html/wp-content \
  wordpress:6.8-php8.3-apache
```

Дополнительные ключи Блока Б:
- `--env-file` — чтение переменных окружения из защищённого файла без передачи секретов в командной строке;
- `--memory=512m` и `--cpus=0.5` — ограничения cgroups на оперативную память (512 МиБ) и процессорное время (0.5 ядра);
- `--restart unless-stopped` — автоматический перезапуск контейнера при сбое и старте службы Docker после перезагрузки (если он не был остановлен вручную).

5. Проверил работу сайта, сохранность записи и применённые ограничения:

```text
$ docker ps
CONTAINER ID   IMAGE                         COMMAND                  CREATED         STATUS         PORTS                                     NAMES
289bf4e93712   wordpress:6.8-php8.3-apache   "docker-entrypoint.s…"   6 seconds ago   Up 5 seconds   0.0.0.0:8080->80/tcp, [::]:8080->80/tcp   wp_web
4e32c77e46d7   mysql:8.0                     "docker-entrypoint.s…"   6 seconds ago   Up 5 seconds   3306/tcp, 33060/tcp                       wp_db

$ docker stats --no-stream
CONTAINER ID   NAME      CPU %     MEM USAGE / LIMIT   MEM %     NET I/O           BLOCK I/O         PIDS
289bf4e93712   wp_web    0.00%     55.12MiB / 512MiB   10.77%    90kB / 63.1kB     627kB / 67.5MB    7
4e32c77e46d7   wp_db     1.49%     370.7MiB / 512MiB   72.40%    10.1kB / 86.7kB   3.93MB / 12.8MB   39

$ docker inspect -f '{{.Name}} Memory={{.HostConfig.Memory}} NanoCpus={{.HostConfig.NanoCpus}} Restart={{.HostConfig.RestartPolicy.Name}} OOMKilled={{.State.OOMKilled}}' wp_db wp_web
/wp_db Memory=536870912 NanoCpus=500000000 Restart=unless-stopped OOMKilled=false
/wp_web Memory=536870912 NanoCpus=500000000 Restart=unless-stopped OOMKilled=false

$ curl -sI http://localhost:8080 | head -n 5
HTTP/1.1 200 OK
Date: Tue, 08 Dec 2026 22:03:44 GMT
Server: Apache/2.4.65 (Debian)
X-Powered-By: PHP/8.3.28
Link: <http://localhost:8080/index.php?rest_route=/>; rel="https://api.w.org/"

$ curl -s http://localhost:8080 | grep -oE "Lab5 WordPress Site|Lab 5 Docker Persistent Post" | sort -u
Lab 5 Docker Persistent Post
Lab5 WordPress Site
```

---

### Часть 6. Доработка скрипта инвентаризации (`script_passport_v5.sh`)

Скопировал `script_passport_v4.sh` в `script_passport_v5.sh`, сохранил прежнюю архитектуру и функции (`usage`, `die`, `cleanup`, `check_privileges`, `check_tool`, `write_section`, `log_run`), обновил версию формата лога на `v5` и добавил раздел `=== Docker ===`. Для извлечения полей использовал шаблоны Go (`--format`) с `LC_ALL=C` и форматирование `awk`.

#### Листинг `script_passport_v5.sh`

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

# Проверка инструментов подсистемы хранения и контейнеризации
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
# (Разделы 1–18 сохранены без изменений из script_passport_v4.sh)
...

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
```

#### Проверка в трёх состояниях Docker

1. **Docker работает с контейнерами (после Части 5) — `PASSPORT/inventory.txt`:**

```text
=== Информация о хосте ===
Дата: Tue Dec  8 22:04:20 UTC 2026
Хост: debian-vm
Режим запуска: root
...
=== Топ-5 процессов по памяти ===
    PID    PPID USER     %MEM CMD
  10978   10953 999      10.3 mysqld
   6595       1 root      3.1 /usr/bin/dockerd -H fd:// --containerd=/run/containerd/containerd.sock
   6485       1 root      1.6 /usr/bin/containerd
  11257   11079 www-data  1.2 apache2 -DFOREGROUND
  11256   11079 www-data  1.1 apache2 -DFOREGROUND
...
=== LVM ===
[Физические тома (PV)]
PV               VG         Fmt    Attr   PSize      PFree
/dev/sdb1        gr01       lvm2   a--    <2.00g     0
/dev/sdc1        gr01       lvm2   a--    <2.00g     0
/dev/sdd1        gr02       lvm2   a--    <2.00g     0
/dev/sde1        gr02       lvm2   a--    <2.00g     0
/dev/sdf1        gr03       lvm2   a--    <2.00g     1016.00m
/dev/sdg1        gr01       lvm2   a--    <2.00g     <1.99g
/dev/sdh1        gr03       lvm2   a--    <2.00g     1016.00m
...
=== Docker ===
Версия клиента: 29.10.1
Версия сервера: 29.10.1

[Образы]
Репозиторий         Тег                 ID               Размер
--------------------------------------------------------------------------------
my-ubuntu            1.0                 e517570bb4c7   119MB
nginx                latest              6a3df739b631   243MB
mysql                8.0                 7dcddc01f13b   1.1GB
hello-world          latest              1e4c05b897a7   25.9kB
wordpress            6.8-php8.3-apache   30bff39330d1   1.06GB
ubuntu               latest              a8417def3fc3   163MB

[Запущенные контейнеры]
ID               Имя          Образ                        Статус             Порты
----------------------------------------------------------------------------------------------------
289bf4e93712   wp_web       wordpress:6.8-php8.3-apache  Up 44 seconds      0.0.0.0:8080->80/tcp, [::]:8080->80/tcp
4e32c77e46d7   wp_db        mysql:8.0                    Up 44 seconds      3306/tcp, 33060/tcp
```

2. **Служба Docker остановлена (`systemctl stop docker docker.socket`):**

```text
$ systemctl stop docker docker.socket
$ /root/lab_05/script_passport_v5.sh /root/lab_05/inventory_docker_stopped.txt
Отчёт успешно сформирован: /root/lab_05/inventory_docker_stopped.txt
$ echo $?
0

# Секция Docker в отчёте:
=== Docker ===
Docker установлен, служба не запущена
```

*(После проверки службу запустил обратно `systemctl start docker` — благодаря `--restart unless-stopped` оба контейнера `wp_db` и `wp_web` автоматически возобновили работу.)*

3. **Docker не установлен (клон снимка `before-lab5`):**

```text
$ /root/lab_05/script_passport_v5.sh
Внимание: утилита 'docker' не найдена. Рекомендуется установить пакет 'docker-ce'.
Отчёт успешно сформирован: PASSPORT/inventory.txt
$ echo $?
0

# Секция Docker в отчёте:
=== Docker ===
Docker не установлен
```

#### Содержимое журнала `PASSPORT/log/report.log`

```text
[2026-12-08 22:04:20] Версия формата отчёта: v5 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (root)
[2026-12-08 22:04:21] Версия формата отчёта: v5 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (root)
[2026-12-08 22:04:24] Версия формата отчёта: v5 | Отчёт: /root/lab_05/inventory_docker_stopped.txt | Запуск от: root (root)
```

---

## Ответы на контрольные вопросы и задания

**1. Чем контейнер отличается от виртуальной машины? Какие механизмы ядра Linux обеспечивают изоляцию контейнера?**  
- **Виртуальная машина (ВМ)** эмулирует аппаратную платформу через гипервизор и запускает полноценную гостевую ОС со **собственным ядром**. Это даёт сильную изоляцию и возможность запускать разные ОС, но требует заметных накладных расходов по памяти, диску и времени загрузки.
- **Контейнер** не содержит собственного ядра и не эмулирует «железо» — это изолированный процесс (или группа процессов) в пользовательском пространстве, использующий **общее ядро хоста**. Контейнер стартует за доли секунды и расходует ресурсы только на само приложение, но привязан к ядру и архитектуре хоста, а уровень изоляции ниже, чем у ВМ.
- **Механизмы ядра Linux:**
  - **namespaces (пространства имён)** — изолируют видимость ресурсов (`pid`, `net`, `mnt`, `uts`, `ipc`, `user`, `cgroup`);
  - **cgroups (контрольные группы)** — ограничивают и учитывают потребление ресурсов (CPU, RAM, I/O);
  - **слоистые ФС (OverlayFS)** — объединяют неизменяемые слои образа с верхним слоем записи контейнера.

**2. Чем образ отличается от контейнера? Что происходит с данными в контейнере при его удалении? Почему `nano` не появился в исходном образе `ubuntu`, когда вы установили его в контейнере?**  
- **Образ (image)** — неизменяемый шаблон (набор слоёв только для чтения + метаданные конфигурации), из которого создаются контейнеры.
- **Контейнер (container)** — запущенный или остановленный экземпляр образа: поверх слоёв образа добавляется собственный тонкий изменяемый слой (read-write layer).
- При удалении контейнера (`docker rm`) его изменяемый слой уничтожается безвозвратно вместе со всеми файлами, созданными внутри (если они не вынесены в volume или bind mount).
- После установки `nano` внутри `base` бинарник `/usr/bin/nano` записался в изменяемый слой именно этого контейнера, а исходные read-only слои образа `ubuntu` не модифицировались.

**3. Что делает `docker commit` и что показывает `docker diff`? Какой слой контейнера попадает в новый образ, а что в образ не попадает?**  
- `docker diff <контейнер>` показывает список изменений в изменяемом слое контейнера относительно его базового образа с пометками `A` (добавлен), `C` (изменён), `D` (удалён).
- `docker commit` сохраняет текущий **изменяемый слой контейнера** в виде нового неизменяемого слоя нового образа.
- В новый образ **не попадают** данные из смонтированных томов (`volume`) и каталогов хоста (`bind mount`), а также временное состояние оперативной памяти и работающие процессы.

**4. Чем образ, созданный через `commit`, хуже образа из `Dockerfile`? Назовите не менее трёх причин и скажите, в каких случаях `commit` всё же уместен.**  
Недостатки `commit`:
1. **Невоспроизводимость:** история шагов утеряна (в `history` видна только команда запуска оболочки), образ нельзя пересобрать заново на новой базовой версии ОС.
2. **Отсутствие прозрачности и аудита:** нельзя заранее просмотреть рецепт сборки и проверить его в системе контроля версий (Git).
3. **Раздутый размер и лишний «мусор»:** в слой попадают кеши `apt`, временные файлы, логи и даже история команд оболочки с возможными секретами (`239MB` против `119MB` из `Dockerfile`).
**Когда уместен `commit`:** для быстрой одноразовой отладки/диагностики (сохранить «снимок» сломанного контейнера для разбора на другой машине) или экспериментального прототипирования перед переносом шагов в `Dockerfile`.

**5. Был ли контейнер MySQL доступен из внешней сети? Почему?**  
Нет, контейнер `wp_db` из внешней сети недоступен. При его запуске не использовался ключ `-p` (публикация порта), а только внутренний порт образа (`3306/tcp`, `33060/tcp`) внутри изолированной пользовательской сети `wp_net`. Обращаться к нему по имени `wp_db:3306` может только контейнер `wp_web` (и другие контейнеры в `wp_net`).

**6. Почему сайт после пересоздания контейнеров в Блоке Б остался доступным и с теми же данными?**  
Потому что все постоянные данные были вынесены за пределы изменяемых слоёв контейнеров с помощью bind mount: файлы базы данных MySQL (включая таблицы, пользователей и опубликованную запись `Lab 5 Docker Persistent Post`) хранились на хосте в `/wp/db_data`, а файлы тем/плагинов/загрузок WordPress — в `/wp/wp_data`. При удалении старых контейнеров эти каталоги сохранились, а новые контейнеры `wp_db` и `wp_web` подключили их обратно.

**7. Как в Docker автоматически запускать контейнеры при старте системы без `docker-compose`?**  
С помощью ключа `--restart` при `docker run` (или `docker update --restart ...`), например `--restart unless-stopped` или `--restart always`. Вместе с автозапуском самой службы `docker.service` через systemd демон автоматически поднимет такие контейнеры после перезагрузки хоста (при `unless-stopped` — если контейнер не был остановлен вручную до выключения).

**8. Как поставить конкретную версию образа и почему тег `latest` нежелателен в учебных и производственных конфигурациях?**  
Конкретная версия указывается через двоеточие после имени репозитория — например, `mysql:8.0`, `ubuntu:24.04`, `wordpress:6.8-php8.3-apache`.  
Тег `latest` нежелателен, так как он является плавающим указателем и со временем начинает ссылаться на новые мажорные версии приложения, что нарушает воспроизводимость, может принести несовместимые изменения и сломать уже настроенные контейнеры при повторной сборке или развёртывании.

**9. Как в Linux посмотреть строку запуска процесса (команду и её ключи), в том числе процесса контейнера?**  
- Командами `ps -ef`, `ps aux` или `ps -fp <PID>` (с флагами `-o pid,args` / `cmd`);
- Через псевдофайловую систему `/proc`: файл `/proc/<PID>/cmdline` (аргументы разделены нулевым байтом `\0`, удобно читать через `tr '\0' ' ' < /proc/<PID>/cmdline`);
- На уровне Docker также можно использовать `docker top <контейнер>` или `docker inspect --format '{{.Path}} {{.Args}}' <контейнер>`.

**10. В чём преимущество передачи параметров через файл (`--env-file`) по сравнению с ключами `-e` в командной строке?**  
1. Значения секретов (паролей, токенов) не попадают в историю команд оболочки (`~/.bash_history`) и в аргументы командной строки процесса `docker run` (которые видны в списке процессов при выполнении).
2. Файл можно защитить правами доступа (`chmod 600`), чтобы его не могли прочитать посторонние пользователи системы.
3. Удобство поддержки: конфигурацию проще обновлять, шаблонизировать и подключать целиком без длинных команд.

**11. Чем опасна команда `docker rm -f $(docker ps -aq)`? Зачем в однострочнике нужен запрос подтверждения и что происходит с данными в bind mount после такой очистки?**  
- Команда без разбора и без подтверждения принудительно (`SIGKILL`) останавливает и удаляет **все** контейнеры на хосте (включая рабочие сервисы, БД и чужие контейнеры на общем сервере).
- Запрос подтверждения (`I AM SURE`) защищает от случайного запуска по ошибке, из истории команд или не на том сервере.
- Изменяемые слои удалённых контейнеров пропадают навсегда, но каталоги хоста, подключённые через `bind mount` (как `/wp/db_data`), и именованные тома **не удаляются** — данные на хосте сохраняются, и к ним можно подключить новые контейнеры.

**12. Как ваш скрипт определяет, что Docker установлен и работает? Что покажет скрипт, если служба остановлена?**  
- Сначала проверяется наличие бинарного файла `docker` через `command -v docker`. Если его нет, скрипт записывает в раздел `Docker` строку `Docker не установлен` и продолжает выполнение с нулевым кодом возврата.
- Если команда `docker` найдена, проверяется состояние службы через `systemctl is-active --quiet docker`. Если служба не активна, выводится `Docker установлен, служба не запущена` и дальнейшие вызовы `docker version`/`images`/`ps` пропускаются без ошибки.
- Только когда служба активна, скрипт запрашивает версии клиента и сервера (`docker version --format`), таблицу образов (`docker images --format`) и список запущенных контейнеров (`docker ps --format`).
