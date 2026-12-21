-- =====================================================================
-- 01_criar_usuario_prf.sql
-- Cria o usuário (esquema) dedicado ao projeto.
-- Executar conectado como SYSTEM no serviço FREEPDB1.
-- Troque a senha antes de executar. Nunca versione a senha real.
-- =====================================================================

-- Usuário = esquema: tudo que o PRF criar fica em PRF.<objeto>
CREATE USER prf IDENTIFIED BY "TROQUE_A_SENHA"
  DEFAULT TABLESPACE users      -- onde os dados dele são gravados
  QUOTA UNLIMITED ON users;     -- espaço liberado para inserir dados

-- Pacote de permissões de desenvolvimento
-- (CREATE SESSION, TABLE, VIEW, PROCEDURE, SEQUENCE, entre outras)
GRANT DB_DEVELOPER_ROLE TO prf;

-- Conferência
SELECT username, default_tablespace, account_status, created
FROM   dba_users
WHERE  username = 'PRF';

SELECT granted_role
FROM   dba_role_privs
WHERE  grantee = 'PRF';
