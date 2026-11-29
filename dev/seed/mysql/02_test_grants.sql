-- Integration tests create and drop scratch databases named qv_it_*.
GRANT ALL PRIVILEGES ON `qv\_it\_%`.* TO 'queravue'@'%';
GRANT PROCESS ON *.* TO 'queravue'@'%';
GRANT SELECT ON performance_schema.* TO 'queravue'@'%';
FLUSH PRIVILEGES;
