#!/usr/bin/env bash
set -euo pipefail

compose=(docker compose -f dev/docker-compose.yml)
query='SELECT `имя`, `город` FROM `пользователи` ORDER BY `ид`;
SELECT `nom`, `spécialité` FROM `café` ORDER BY `id`;'
expected=$(printf 'Олексій\tКиїв\nМарія\tЛьвів\nCafé de Flore\tCroissant\nLes Deux Magots\tEspresso')

for engine in mysql mariadb tidb; do
  case "$engine" in
    mysql) client='exec mysql --default-character-set=utf8mb4 -N -B -uroot -p"$MYSQL_ROOT_PASSWORD" queravue' ;;
    mariadb) client='exec mariadb --default-character-set=utf8mb4 -N -B -uroot -p"$MARIADB_ROOT_PASSWORD" queravue' ;;
    tidb) client='exec mysql --default-character-set=utf8mb4 -N -B -h tidb -P 4000 -uroot queravue' ;;
  esac
  service=$engine
  [[ $engine == tidb ]] && service=mysql
  actual=$(printf '%s\n' "$query" | "${compose[@]}" exec -T "$service" sh -c "$client")
  if [[ $actual != "$expected" ]]; then
    printf '%s seed values differ:\n%s\n' "$engine" "$actual" >&2
    exit 1
  fi
  printf '%s seed values are UTF-8\n' "$engine"
done
