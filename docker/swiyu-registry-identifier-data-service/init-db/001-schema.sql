-- The official app expects a "data" schema (spring.jpa.properties.hibernate.default_schema)
-- but only creates tables in it, never the schema itself. Postgres' official image runs
-- any *.sql file under /docker-entrypoint-initdb.d on first init, so this creates it upfront.
CREATE SCHEMA IF NOT EXISTS data;
