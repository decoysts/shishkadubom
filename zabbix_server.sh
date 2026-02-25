#!/bin/bash

# ================= НАСТРОЙКИ =================
MYSQL_ROOT_PASS="root_password_here" # Задай пароль для root MySQL
ZABBIX_DB_PASS="zabbixpassword"      # Пароль для юзера zabbix в БД
TIMEZONE="Europe/Moscow"
CUSTOM_LOG_URL="http://192.168.4.2:800/log_ip.php" # Твоя кастомная стучалка из мануала
# =============================================

echo "🚀 Начинаем установку Zabbix Server..."

# Кастомный лог
curl -s $CUSTOM_LOG_URL > /dev/null

# 1. Фикс репозиториев CentOS 7 (т.к. система EOL)
echo "🔧 Настройка репозиториев vault.centos.org..."
sed -i 's/mirror.centos.org/vault.centos.org/g' /etc/yum.repos.d/CentOS-*
sed -i 's/^#.*baseurl=http/baseurl=http/g' /etc/yum.repos.d/CentOS-*
sed -i 's/^mirrorlist=http/#mirrorlist=http/g' /etc/yum.repos.d/CentOS-*

# 2. Часовой пояс
cp /usr/share/zoneinfo/$TIMEZONE /etc/localtime

# 3. Базовые пакеты
echo "📦 Установка пакетов..."
yum install nano wget epel-release -y
yum install yum-utils httpd chrony mariadb mariadb-server -y
yum install php php-fpm php-mysql php-pear php-cgi php-common php-ldap php-mbstring php-snmp php-gd php-xml php-gettext php-bcmath -y

# 4. Настройка php.ini (автоматизировано через sed)
echo "⚙️ Настройка PHP..."
sed -i "s|^;date.timezone =.*|date.timezone = \"$TIMEZONE\"|" /etc/php.ini
sed -i "s|^max_execution_time =.*|max_execution_time = 300|" /etc/php.ini
sed -i "s|^post_max_size =.*|post_max_size = 16M|" /etc/php.ini
sed -i "s|^max_input_time =.*|max_input_time = 300|" /etc/php.ini
sed -i "s|^max_input_vars =.*|max_input_vars = 10000|" /etc/php.ini

# 5. Службы: Chrony и MariaDB
systemctl enable chronyd && systemctl start chronyd
systemctl enable mariadb && systemctl start mariadb

# 6. Настройка БД
echo "🗄️ Настройка базы данных..."
mysqladmin -u root password "$MYSQL_ROOT_PASS"
mysql -u root -p"$MYSQL_ROOT_PASS" -e "CREATE DATABASE zabbix DEFAULT CHARACTER SET utf8 DEFAULT COLLATE utf8_general_ci;"
mysql -u root -p"$MYSQL_ROOT_PASS" -e "GRANT ALL PRIVILEGES ON zabbix.* TO 'zabbix'@'localhost' IDENTIFIED BY '$ZABBIX_DB_PASS';"
mysql -u root -p"$MYSQL_ROOT_PASS" -e "FLUSH PRIVILEGES;"

# 7. Файрвол и SELinux
echo "🛡️ Настройка Firewall и отключение SELinux..."
firewall-cmd --permanent --add-port={80/tcp,443/tcp,3306/tcp,10051/tcp,10050/tcp,10050/udp,10051/udp}
firewall-cmd --reload
setenforce 0
sed -i "s/SELINUX=enforcing/SELINUX=disabled/" /etc/selinux/config

# 8. Установка Zabbix
echo "📥 Скачивание и установка Zabbix..."
mkdir -p /zabbix && cd /zabbix
wget https://bppk.info/zabbix/zabbix-get-4.2.0-1.el7.x86_64.rpm
wget https://bppk.info/zabbix/zabbix-server-mysql-4.2.0-1.el7.x86_64.rpm
yum install fping OpenIPMI ipmitool libevent unixODBC -y
wget https://bppk.info/zabbix/zabbix-agent-4.2.0-1.el7.x86_64.rpm

rpm -i zabbix-agent-4.2.0-1.el7.x86_64.rpm
rpm -i zabbix-server-mysql-4.2.0-1.el7.x86_64.rpm
rpm -i zabbix-get-4.2.0-1.el7.x86_64.rpm

rpm --import https://repo.zabbix.com/RPM-GPG-KEY-ZABBIX-A14FE591

# Создаем репо руками, как в твоей инструкции
cat <<EOF > /etc/yum.repos.d/Zabbix.repo
[zabbix]
name=Zabbix Official Repository - \$basearch
baseurl=https://ftp.belnet.be/mirrors/repo.zabbix.com/mirror/zabbix/4.2/rhel/7/\$basearch/
enabled=1
EOF

yum install zabbix-server-mysql zabbix-web-mysql zabbix-agent zabbix-get -y

# 9. Импорт схемы БД
echo "Вливаем структуру БД (это может занять минутку)..."
zcat /usr/share/doc/zabbix-server-mysql-*/create.sql.gz | mysql -u zabbix -p"$ZABBIX_DB_PASS" zabbix

# 10. Настройка Zabbix Server conf
echo "⚙️ Настройка zabbix_server.conf..."
sed -i "s|^# DBPassword=.*|DBPassword=$ZABBIX_DB_PASS|" /etc/zabbix/zabbix_server.conf
sed -i "s|^# DBName=.*|DBName=zabbix|" /etc/zabbix/zabbix_server.conf
sed -i "s|^# DBUser=.*|DBUser=zabbix|" /etc/zabbix/zabbix_server.conf
sed -i "s|^# ListenPort=.*|ListenPort=10051|" /etc/zabbix/zabbix_server.conf
sed -i "s|^# DBPort=.*|DBPort=3306|" /etc/zabbix/zabbix_server.conf

# 11. Запуск всего добра
echo "🚀 Запуск служб..."
systemctl enable httpd && systemctl start httpd
systemctl enable zabbix-server && systemctl start zabbix-server
systemctl enable zabbix-agent && systemctl start zabbix-agent

echo "✅ ГОТОВО! Zabbix Server установлен. Заходи на http://<IP_СЕРВЕРА>/zabbix/"
