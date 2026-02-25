#!/bin/bash

# ================= НАСТРОЙКИ =================
ZABBIX_SERVER_IP="192.168.X.X" # <--- ОБЯЗАТЕЛЬНО УКАЖИ IP ТВОЕГО СЕРВЕРА ZABBIX!
TIMEZONE="Europe/Moscow"
CUSTOM_LOG_URL="http://192.168.4.2:800/log_ip.php"
# =============================================

echo "🚀 Начинаем установку Zabbix Agent..."

curl -s $CUSTOM_LOG_URL > /dev/null

# 1. Фикс репозиториев
echo "🔧 Настройка репозиториев vault.centos.org..."
sed -i 's/mirror.centos.org/vault.centos.org/g' /etc/yum.repos.d/CentOS-*
sed -i 's/^#.*baseurl=http/baseurl=http/g' /etc/yum.repos.d/CentOS-*
sed -i 's/^mirrorlist=http/#mirrorlist=http/g' /etc/yum.repos.d/CentOS-*

# 2. Часовой пояс
cp /usr/share/zoneinfo/$TIMEZONE /etc/localtime

# 3. Установка пакетов
echo "📦 Установка пакетов..."
yum install nano wget epel-release yum-utils chrony -y

systemctl enable chronyd && systemctl start chronyd

# 4. Файрвол и SELinux
echo "🛡️ Настройка Firewall и отключение SELinux..."
firewall-cmd --permanent --add-port={10050/tcp,10050/udp}
firewall-cmd --reload
setenforce 0
sed -i "s/SELINUX=enforcing/SELINUX=disabled/" /etc/selinux/config

# 5. Установка Агента
echo "📥 Скачивание и установка агента..."
wget https://bppk.info/zabbix/zabbix-agent-4.2.0-1.el7.x86_64.rpm
rpm -i zabbix-agent-4.2.0-1.el7.x86_64.rpm

# 6. Настройка zabbix_agentd.conf (автоматизировано)
echo "⚙️ Настройка zabbix_agentd.conf..."
sed -i "s|^Server=.*|Server=$ZABBIX_SERVER_IP|" /etc/zabbix/zabbix_agentd.conf
sed -i "s|^ServerActive=.*|ServerActive=$ZABBIX_SERVER_IP|" /etc/zabbix/zabbix_agentd.conf
sed -i "s|^# ListenIP=.*|ListenIP=0.0.0.0|" /etc/zabbix/zabbix_agentd.conf
sed -i "s|^# ListenPort=.*|ListenPort=10050|" /etc/zabbix/zabbix_agentd.conf

# 7. Запуск службы
systemctl enable zabbix-agent && systemctl start zabbix-agent

echo "✅ ГОТОВО! Zabbix Agent установлен и смотрит на сервер $ZABBIX_SERVER_IP"
