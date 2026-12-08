-- =====================================================================
-- AFRIBANK — Schéma de la base de formation
-- Cours « SQL Boosté par l'IA » — DataLendo
-- ---------------------------------------------------------------------
-- Afribank est une banque FICTIVE. Toutes les données sont synthétiques.
-- Moteur de référence : PostgreSQL 14 ou plus récent.
-- Ordre d'exécution : 01_schema.sql → 02_generate_data.sql
-- Ce script peut être relancé : il supprime puis recrée le schéma.
-- =====================================================================

DROP SCHEMA IF EXISTS afribank CASCADE;
CREATE SCHEMA afribank;
SET search_path TO afribank;

-- ---------------------------------------------------------------------
-- 1. branches : les agences d'Afribank
--    Granularité : 1 ligne = 1 agence
-- ---------------------------------------------------------------------
CREATE TABLE branches (
    branch_id    INTEGER      PRIMARY KEY,
    branch_code  VARCHAR(10)  NOT NULL UNIQUE,      -- ex. KIN-01
    branch_name  VARCHAR(100) NOT NULL,
    city         VARCHAR(60)  NOT NULL,
    country      VARCHAR(60)  NOT NULL,
    opened_on    DATE         NOT NULL
);

-- ---------------------------------------------------------------------
-- 2. products : le catalogue des produits bancaires
--    Granularité : 1 ligne = 1 produit
-- ---------------------------------------------------------------------
CREATE TABLE products (
    product_id     INTEGER       PRIMARY KEY,
    product_code   VARCHAR(20)   NOT NULL UNIQUE,
    product_name   VARCHAR(100)  NOT NULL,
    category       VARCHAR(20)   NOT NULL
        CHECK (category IN ('current_account', 'savings', 'loan', 'card', 'mobile')),
    monthly_fee    NUMERIC(8,2)  NOT NULL DEFAULT 0 CHECK (monthly_fee >= 0),
    interest_rate  NUMERIC(5,2)  CHECK (interest_rate >= 0),   -- en % annuel ; NULL si sans objet
    launched_on    DATE          NOT NULL
);

-- ---------------------------------------------------------------------
-- 3. employees : les employés, rattachés à une agence
--    Granularité : 1 ligne = 1 employé
--    manager_id pointe vers un autre employé (relation hiérarchique)
-- ---------------------------------------------------------------------
CREATE TABLE employees (
    employee_id  INTEGER      PRIMARY KEY,
    branch_id    INTEGER      NOT NULL REFERENCES branches (branch_id),
    first_name   VARCHAR(50)  NOT NULL,
    last_name    VARCHAR(50)  NOT NULL,
    job_title    VARCHAR(40)  NOT NULL
        CHECK (job_title IN ('network_director', 'branch_manager', 'account_officer',
                             'teller', 'loan_officer', 'customer_service')),
    manager_id   INTEGER      REFERENCES employees (employee_id),
    hire_date    DATE         NOT NULL
);

-- ---------------------------------------------------------------------
-- 4. customers : les clients
--    Granularité : 1 ligne = 1 client
--    Un client peut ne détenir aucun compte (inscription non finalisée).
-- ---------------------------------------------------------------------
CREATE TABLE customers (
    customer_id  INTEGER      PRIMARY KEY,
    first_name   VARCHAR(50)  NOT NULL,
    last_name    VARCHAR(50)  NOT NULL,
    gender       CHAR(1)      CHECK (gender IN ('F', 'M')),
    birth_date   DATE,                                   -- peut être inconnue
    email        VARCHAR(120),                           -- facultatif
    phone        VARCHAR(20),                            -- facultatif
    city         VARCHAR(60)  NOT NULL,
    country      VARCHAR(60)  NOT NULL,
    segment      VARCHAR(20)  NOT NULL
        CHECK (segment IN ('retail', 'professional', 'sme')),
    branch_id    INTEGER      NOT NULL REFERENCES branches (branch_id),   -- agence de rattachement
    advisor_id   INTEGER      REFERENCES employees (employee_id),         -- conseiller attitré, facultatif
    signup_date  DATE         NOT NULL
);

-- ---------------------------------------------------------------------
-- 5. accounts : les comptes détenus par les clients
--    Granularité : 1 ligne = 1 compte
--    Un client peut avoir plusieurs comptes.
-- ---------------------------------------------------------------------
CREATE TABLE accounts (
    account_id      INTEGER      PRIMARY KEY,
    account_number  VARCHAR(20)  NOT NULL UNIQUE,
    customer_id     INTEGER      NOT NULL REFERENCES customers (customer_id),
    product_id      INTEGER      NOT NULL REFERENCES products (product_id),
    branch_id       INTEGER      NOT NULL REFERENCES branches (branch_id),
    opened_on       DATE         NOT NULL,
    closed_on       DATE,
    status          VARCHAR(10)  NOT NULL
        CHECK (status IN ('active', 'dormant', 'closed')),
    CHECK (closed_on IS NULL OR closed_on >= opened_on)
);

-- ---------------------------------------------------------------------
-- 6. transactions : les mouvements sur les comptes
--    Granularité : 1 ligne = 1 opération sur 1 compte
--    Règle métier : amount est toujours positif ; le sens (entrée ou
--    sortie) est donné par transaction_type.
--    Tous les montants sont exprimés en dollars US (USD), la devise de
--    consolidation du groupe.
-- ---------------------------------------------------------------------
CREATE TABLE transactions (
    transaction_id    BIGINT        PRIMARY KEY,
    account_id        INTEGER       NOT NULL REFERENCES accounts (account_id),
    transaction_date  TIMESTAMP     NOT NULL,
    transaction_type  VARCHAR(20)   NOT NULL
        CHECK (transaction_type IN ('deposit', 'withdrawal', 'transfer_in', 'transfer_out',
                                    'card_payment', 'mobile_money', 'fee')),
    channel           VARCHAR(15)   NOT NULL
        CHECK (channel IN ('branch', 'atm', 'agent', 'mobile_app', 'web', 'pos', 'system')),
    amount            NUMERIC(14,2) NOT NULL CHECK (amount > 0),
    status            VARCHAR(10)   NOT NULL
        CHECK (status IN ('completed', 'failed', 'cancelled'))
);

-- ---------------------------------------------------------------------
-- 7. loans : les crédits accordés
--    Granularité : 1 ligne = 1 crédit
-- ---------------------------------------------------------------------
CREATE TABLE loans (
    loan_id           INTEGER        PRIMARY KEY,
    customer_id       INTEGER        NOT NULL REFERENCES customers (customer_id),
    product_id        INTEGER        NOT NULL REFERENCES products (product_id),
    branch_id         INTEGER        NOT NULL REFERENCES branches (branch_id),
    loan_officer_id   INTEGER        REFERENCES employees (employee_id),
    principal_amount  NUMERIC(14,2)  NOT NULL CHECK (principal_amount > 0),
    interest_rate     NUMERIC(5,2)   NOT NULL CHECK (interest_rate >= 0),
    term_months       INTEGER        NOT NULL CHECK (term_months > 0),
    disbursed_on      DATE           NOT NULL,
    status            VARCHAR(10)    NOT NULL
        CHECK (status IN ('current', 'late', 'defaulted', 'repaid'))
);

-- ---------------------------------------------------------------------
-- 8. loan_payments : l'échéancier et les remboursements
--    Granularité : 1 ligne = 1 échéance mensuelle d'un crédit
--    payment_date et amount_paid sont NULL tant que rien n'est payé.
-- ---------------------------------------------------------------------
CREATE TABLE loan_payments (
    payment_id      BIGINT         PRIMARY KEY,
    loan_id         INTEGER        NOT NULL REFERENCES loans (loan_id),
    installment_no  INTEGER        NOT NULL CHECK (installment_no > 0),
    due_date        DATE           NOT NULL,
    amount_due      NUMERIC(14,2)  NOT NULL CHECK (amount_due > 0),
    payment_date    DATE,
    amount_paid     NUMERIC(14,2)  CHECK (amount_paid >= 0),
    status          VARCHAR(10)    NOT NULL
        CHECK (status IN ('paid', 'late', 'missed', 'upcoming')),
    UNIQUE (loan_id, installment_no)
);

-- Index sur les clés étrangères les plus utilisées dans les jointures
CREATE INDEX idx_accounts_customer     ON accounts (customer_id);
CREATE INDEX idx_transactions_account  ON transactions (account_id);
CREATE INDEX idx_transactions_date     ON transactions (transaction_date);
CREATE INDEX idx_loans_customer        ON loans (customer_id);
CREATE INDEX idx_loan_payments_loan    ON loan_payments (loan_id);

COMMENT ON SCHEMA afribank IS 'Base de formation fictive du cours SQL Boosté par l''IA (DataLendo). Données synthétiques.';

-- =====================================================================
-- AFRIBANK — Génération des données de formation
-- Cours « SQL Boosté par l'IA » — DataLendo
-- ---------------------------------------------------------------------
-- À exécuter APRÈS 01_schema.sql.
--
-- LA GRAINE (seed)
-- Chaque apprenant peut recevoir sa propre variante de la base : même
-- structure, mêmes règles métier, mais des valeurs différentes. Pour
-- cela, change la valeur de la graine ci-dessous (n'importe quel texte).
-- Avec la même graine, on obtient toujours exactement les mêmes données,
-- quel que soit l'ordinateur.
--
-- Date de photographie des données : 30 juin 2026. Rien n'existe après.
-- Période des transactions : 1er janvier 2024 → 30 juin 2026.
-- =====================================================================

SET search_path TO afribank;

DROP SCHEMA IF EXISTS afribank_gen CASCADE;
CREATE SCHEMA afribank_gen;

CREATE TABLE afribank_gen.params (seed TEXT, snapshot DATE);
INSERT INTO afribank_gen.params VALUES (
    'afribank',          -- <<< LA GRAINE : remplace ce texte pour obtenir ta variante
    DATE '2026-06-30'
);

-- ---------------------------------------------------------------------
-- Générateur pseudo-aléatoire déterministe : u(clé) renvoie un nombre
-- entre 0 et 1, toujours le même pour une même graine et une même clé.
-- ---------------------------------------------------------------------
CREATE FUNCTION afribank_gen.u(k TEXT) RETURNS DOUBLE PRECISION
LANGUAGE sql STABLE AS $$
    SELECT ('x' || substr(md5((SELECT seed FROM afribank_gen.params) || ':' || k), 1, 12))::bit(48)::bigint
           / 281474976710656.0
$$;

-- loi normale centrée réduite (Box-Muller)
CREATE FUNCTION afribank_gen.n(k TEXT) RETURNS DOUBLE PRECISION
LANGUAGE sql STABLE AS $$
    SELECT sqrt(-2 * ln(greatest(afribank_gen.u(k || '#a'), 1e-12)))
         * cos(2 * pi() * afribank_gen.u(k || '#b'))
$$;

-- choisir un élément d'un tableau
CREATE FUNCTION afribank_gen.pick(arr TEXT[], k TEXT) RETURNS TEXT
LANGUAGE sql STABLE AS $$
    SELECT arr[1 + floor(afribank_gen.u(k) * array_length(arr, 1))::int]
$$;

-- retirer les accents (pour les adresses e-mail)
CREATE FUNCTION afribank_gen.ascii(t TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT lower(translate(t, 'àâäéèêëîïôöùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ'' ', 'aaaeeeeiioouuucAAAEEEEIIOOUUUC'))
$$;

-- Prénoms et noms (fictifs, courants en Afrique francophone)
CREATE TABLE afribank_gen.names (kind TEXT, country TEXT, list TEXT[]);
INSERT INTO afribank_gen.names VALUES
 ('F', NULL, ARRAY['Grâce','Divine','Esther','Aminata','Fatou','Aïcha','Mariam','Awa','Christelle','Nadège',
                   'Ruth','Sarah','Prisca','Josiane','Clarisse','Mireille','Rachel','Bintou','Kadiatou','Florence',
                   'Ornella','Patience','Gloria','Sandrine','Mélanie','Rokia','Nafissatou','Brigitte','Joëlle','Annick']),
 ('M', NULL, ARRAY['Jean','Patrick','Christian','Joël','Moussa','Ibrahima','Mamadou','Cheikh','Serge','Didier',
                   'Arsène','Fabrice','Hervé','Junior','Olivier','Emmanuel','Yannick','Landry','Boris','Kevin',
                   'Alain','Thierry','Ousmane','Abdoulaye','Pascal','Rodrigue','Franck','Blaise','Gédéon','Samuel']),
 ('L', 'RD Congo',      ARRAY['Mukendi','Kalala','Mbuyi','Ilunga','Tshibangu','Kasongo','Lukusa','Mwamba','Bahati','Amani',
                              'Mugisho','Bisimwa','Ngoy','Kanku','Lumbala','Kabeya','Mulumba','Nsimba','Makiese','Lokombe']),
 ('L', 'Côte d''Ivoire', ARRAY['Kouassi','Yao','Konan','Kouamé','N''Guessan','Diabaté','Coulibaly','Touré','Aka','Brou',
                              'Koné','Bamba','Traoré','Soro','Gnagne','Kacou','Assi','Ehouman','Djè','Tanoh']),
 ('L', 'Sénégal',       ARRAY['Diop','Ndiaye','Fall','Sow','Ba','Sy','Gueye','Faye','Sarr','Diallo',
                              'Mbaye','Ndour','Cissé','Thiam','Kane','Seck','Niang','Dieng','Wade','Camara']),
 ('L', 'Cameroun',      ARRAY['Ngono','Mbarga','Fotso','Kamga','Tchoupo','Essomba','Atangana','Ndongo','Talla','Fouda',
                              'Manga','Biyong','Nkoulou','Tchinda','Ewane','Ngassa','Moukoko','Eto''o','Abega','Djomo']);

-- =====================================================================
-- 1. AGENCES (fixes)
-- =====================================================================
INSERT INTO branches (branch_id, branch_code, branch_name, city, country, opened_on) VALUES
 ( 1, 'KIN-01', 'Afribank Kinshasa Gombe',     'Kinshasa',   'RD Congo',      DATE '2012-03-01'),
 ( 2, 'KIN-02', 'Afribank Kinshasa Limete',    'Kinshasa',   'RD Congo',      DATE '2016-09-15'),
 ( 3, 'LUB-01', 'Afribank Lubumbashi Centre',  'Lubumbashi', 'RD Congo',      DATE '2014-05-02'),
 ( 4, 'GOM-01', 'Afribank Goma',               'Goma',       'RD Congo',      DATE '2018-02-12'),
 ( 5, 'BKV-01', 'Afribank Bukavu',             'Bukavu',     'RD Congo',      DATE '2025-04-01'),
 ( 6, 'ABJ-01', 'Afribank Abidjan Plateau',    'Abidjan',    'Côte d''Ivoire', DATE '2013-01-07'),
 ( 7, 'ABJ-02', 'Afribank Abidjan Cocody',     'Abidjan',    'Côte d''Ivoire', DATE '2017-06-19'),
 ( 8, 'BKE-01', 'Afribank Bouaké',             'Bouaké',     'Côte d''Ivoire', DATE '2019-10-01'),
 ( 9, 'DKR-01', 'Afribank Dakar Plateau',      'Dakar',      'Sénégal',       DATE '2013-11-04'),
 (10, 'THS-01', 'Afribank Thiès',              'Thiès',      'Sénégal',       DATE '2020-03-02'),
 (11, 'DLA-01', 'Afribank Douala Akwa',        'Douala',     'Cameroun',      DATE '2015-04-13'),
 (12, 'YDE-01', 'Afribank Yaoundé Centre',     'Yaoundé',    'Cameroun',      DATE '2018-08-27');

-- poids de chaque agence dans la clientèle (somme = 100)
CREATE TABLE afribank_gen.branch_weight AS
SELECT b.branch_id, w.weight,
       sum(w.weight) OVER (ORDER BY b.branch_id) - w.weight AS lo,
       sum(w.weight) OVER (ORDER BY b.branch_id)            AS hi
FROM branches b
JOIN (VALUES (1,16),(2,9),(3,8),(4,6),(5,3),(6,14),(7,9),(8,5),(9,12),(10,5),(11,8),(12,5)) AS w(branch_id, weight)
  ON w.branch_id = b.branch_id;

-- =====================================================================
-- 2. PRODUITS (fixes)
-- =====================================================================
INSERT INTO products (product_id, product_code, product_name, category, monthly_fee, interest_rate, launched_on) VALUES
 ( 1, 'CUR-STD',      'Compte courant Essentiel',  'current_account',  0.00, NULL,  DATE '2012-03-01'),
 ( 2, 'CUR-PRO',      'Compte courant Pro',        'current_account',  8.00, NULL,  DATE '2012-03-01'),
 ( 3, 'CUR-PME',      'Compte PME',                'current_account', 15.00, NULL,  DATE '2015-01-05'),
 ( 4, 'SAV-PLUS',     'Épargne Plus',              'savings',          0.00, 4.50,  DATE '2012-03-01'),
 ( 5, 'SAV-JEUNE',    'Épargne Jeune',             'savings',          0.00, 5.00,  DATE '2019-09-02'),
 ( 6, 'CRD-CLASSIC',  'Carte Visa Classic',        'card',             0.00, NULL,  DATE '2014-01-06'),
 ( 7, 'CRD-GOLD',     'Carte Visa Gold',           'card',            10.00, NULL,  DATE '2016-01-04'),
 ( 8, 'MOB-WALLET',   'Afribank Mobile',           'mobile',           0.00, NULL,  DATE '2024-03-01'),
 ( 9, 'LN-PERSO',     'Crédit personnel',          'loan',             0.00, 14.00, DATE '2012-03-01'),
 (10, 'LN-AUTO',      'Crédit auto',               'loan',             0.00, 11.50, DATE '2015-06-01'),
 (11, 'LN-PME',       'Crédit PME',                'loan',             0.00, 12.00, DATE '2015-01-05'),
 (12, 'LN-IMMO',      'Crédit immobilier',         'loan',             0.00,  9.00, DATE '2018-01-08'),
 (13, 'SAV-DIASPORA', 'Épargne Diaspora',          'savings',          0.00, 5.50,  DATE '2026-06-01');

-- =====================================================================
-- 3. EMPLOYÉS
-- =====================================================================
-- le directeur du réseau
INSERT INTO employees (employee_id, branch_id, first_name, last_name, job_title, manager_id, hire_date)
VALUES (1, 1, 'Mireille', 'Kabeya', 'network_director', NULL, DATE '2012-01-16');

-- un directeur par agence (id 2 à 13)
INSERT INTO employees (employee_id, branch_id, first_name, last_name, job_title, manager_id, hire_date)
SELECT b.branch_id + 1,
       b.branch_id,
       afribank_gen.pick(CASE WHEN afribank_gen.u('emgr-g' || b.branch_id) < 0.4
                              THEN (SELECT list FROM afribank_gen.names WHERE kind = 'F')
                              ELSE (SELECT list FROM afribank_gen.names WHERE kind = 'M') END,
                         'emgr-f' || b.branch_id),
       afribank_gen.pick((SELECT list FROM afribank_gen.names WHERE kind = 'L' AND country = b.country),
                         'emgr-l' || b.branch_id),
       'branch_manager',
       1,
       b.opened_on + floor(afribank_gen.u('emgr-h' || b.branch_id) * 60)::int
FROM branches b;

-- le personnel de chaque agence
CREATE TABLE afribank_gen.staff AS
SELECT b.branch_id, b.country, b.opened_on, r.job_title, r.role_order, s.n
FROM branches b
CROSS JOIN (VALUES ('account_officer', 1, 2, 3), ('teller', 2, 2, 2),
                   ('loan_officer', 3, 1, 2), ('customer_service', 4, 1, 1)) AS r(job_title, role_order, base, extra)
CROSS JOIN LATERAL generate_series(1, r.base + floor(afribank_gen.u('staff:' || b.branch_id || ':' || r.job_title)
                                                     * (r.extra + 1))::int) AS s(n);

INSERT INTO employees (employee_id, branch_id, first_name, last_name, job_title, manager_id, hire_date)
SELECT 13 + row_number() OVER (ORDER BY st.branch_id, st.role_order, st.n),
       st.branch_id,
       afribank_gen.pick(CASE WHEN afribank_gen.u(k || 'g') < 0.5
                              THEN (SELECT list FROM afribank_gen.names WHERE kind = 'F')
                              ELSE (SELECT list FROM afribank_gen.names WHERE kind = 'M') END, k || 'f'),
       afribank_gen.pick((SELECT list FROM afribank_gen.names WHERE kind = 'L' AND country = st.country), k || 'l'),
       st.job_title,
       st.branch_id + 1,
       greatest(st.opened_on, DATE '2014-01-01')
         + floor(afribank_gen.u(k || 'h') * (DATE '2026-03-31' - greatest(st.opened_on, DATE '2014-01-01')))::int
FROM afribank_gen.staff st
CROSS JOIN LATERAL (SELECT 'emp:' || st.branch_id || ':' || st.job_title || ':' || st.n || ':' AS k) kk;

-- =====================================================================
-- 4. CLIENTS
-- =====================================================================
CREATE TABLE afribank_gen.cust AS
WITH base AS (
    SELECT g AS customer_id, 'c' || g || ':' AS k FROM generate_series(1, 3000) g
), withbranch AS (
    SELECT base.*, bw.branch_id
    FROM base
    JOIN afribank_gen.branch_weight bw
      ON afribank_gen.u(base.k || 'branch') * 100 >= bw.lo
     AND afribank_gen.u(base.k || 'branch') * 100 <  bw.hi
)
SELECT w.customer_id, w.k, w.branch_id, b.city, b.country,
       CASE WHEN afribank_gen.u(w.k || 'gender') < 0.48 THEN 'F' ELSE 'M' END AS gender,
       CASE WHEN afribank_gen.u(w.k || 'seg') < 0.82 THEN 'retail'
            WHEN afribank_gen.u(w.k || 'seg') < 0.94 THEN 'professional'
            ELSE 'sme' END AS segment,
       -- les inscriptions s'accélèrent avec le temps
       greatest(DATE '2018-01-01', b.opened_on)
         + floor(power(afribank_gen.u(w.k || 'signup'), 0.7)
                 * ((SELECT snapshot FROM afribank_gen.params) - 15 - greatest(DATE '2018-01-01', b.opened_on)))::int
         AS signup_date
FROM withbranch w
JOIN branches b ON b.branch_id = w.branch_id;

-- les conseillers de clientèle de chaque agence, numérotés
CREATE TABLE afribank_gen.officers AS
SELECT branch_id, employee_id,
       row_number() OVER (PARTITION BY branch_id ORDER BY employee_id) AS rn,
       count(*)     OVER (PARTITION BY branch_id)                      AS cnt
FROM employees WHERE job_title = 'account_officer';

INSERT INTO customers (customer_id, first_name, last_name, gender, birth_date, email, phone,
                       city, country, segment, branch_id, advisor_id, signup_date)
SELECT c.customer_id, fn.v, ln.v, c.gender,
       CASE WHEN afribank_gen.u(c.k || 'nobirth') < 0.03 THEN NULL
            ELSE c.signup_date - (365.25 * (19 + power(afribank_gen.u(c.k || 'age'), 1.4) * 52))::int END,
       CASE WHEN afribank_gen.u(c.k || 'noemail') < 0.28 THEN NULL
            ELSE afribank_gen.ascii(fn.v) || '.' || afribank_gen.ascii(ln.v)
                 || CASE WHEN afribank_gen.u(c.k || 'emailnum') < 0.5 THEN '' ELSE (10 + floor(afribank_gen.u(c.k || 'en') * 89))::text END
                 || '@' || afribank_gen.pick(ARRAY['mail.example','courriel.example','boite.example'], c.k || 'dom') END,
       CASE WHEN afribank_gen.u(c.k || 'nophone') < 0.07 THEN NULL
            ELSE CASE c.country WHEN 'RD Congo' THEN '+243' WHEN 'Côte d''Ivoire' THEN '+225'
                                WHEN 'Sénégal' THEN '+221' ELSE '+237' END
                 || lpad(floor(afribank_gen.u(c.k || 'phone') * 1e9)::bigint::text, 9, '0') END,
       c.city, c.country, c.segment, c.branch_id,
       CASE WHEN c.segment IN ('professional', 'sme') OR afribank_gen.u(c.k || 'adv') < 0.3
            THEN o.employee_id END,
       c.signup_date
FROM afribank_gen.cust c
CROSS JOIN LATERAL (SELECT afribank_gen.pick((SELECT list FROM afribank_gen.names WHERE kind = c.gender), c.k || 'fn') AS v) fn
CROSS JOIN LATERAL (SELECT afribank_gen.pick((SELECT list FROM afribank_gen.names WHERE kind = 'L' AND country = c.country), c.k || 'ln') AS v) ln
JOIN afribank_gen.officers o
  ON o.branch_id = c.branch_id
 AND o.rn = 1 + floor(afribank_gen.u(c.k || 'advpick') * o.cnt)::int;

-- =====================================================================
-- 5. COMPTES
-- =====================================================================
CREATE TABLE afribank_gen.acc AS
WITH holders AS (   -- 4 % des clients n'ont jamais ouvert de compte
    SELECT c.*, date_part('year', age(c.signup_date, coalesce(c.birth_date, c.signup_date - 12000)))::int AS age_at_signup,
           (SELECT snapshot FROM afribank_gen.params) AS snap
    FROM customers c
    WHERE afribank_gen.u('c' || c.customer_id || ':noacc') >= 0.04
), cand AS (
    -- le compte courant
    SELECT h.customer_id, h.branch_id, h.segment, 1 AS ord,
           CASE h.segment WHEN 'retail' THEN 1 WHEN 'professional' THEN 2 ELSE 3 END AS product_id,
           least(h.signup_date + floor(afribank_gen.u('a' || h.customer_id || ':cur') * 20)::int, h.snap) AS opened_on
    FROM holders h
    UNION ALL
    -- l'épargne (35 %)
    SELECT h.customer_id, h.branch_id, h.segment, 2,
           CASE WHEN h.age_at_signup < 30 THEN 5 ELSE 4 END,
           h.signup_date + floor(afribank_gen.u('a' || h.customer_id || ':savd') * (h.snap - h.signup_date))::int
    FROM holders h WHERE afribank_gen.u('a' || h.customer_id || ':sav') < 0.35
    UNION ALL
    -- la carte (25 %)
    SELECT h.customer_id, h.branch_id, h.segment, 3,
           CASE WHEN h.segment <> 'retail' AND afribank_gen.u('a' || h.customer_id || ':gold') < 0.6 THEN 7 ELSE 6 END,
           h.signup_date + floor(afribank_gen.u('a' || h.customer_id || ':crdd') * least(400, h.snap - h.signup_date))::int
    FROM holders h WHERE afribank_gen.u('a' || h.customer_id || ':crd') < 0.25
    UNION ALL
    -- le portefeuille mobile, lancé en mars 2024 (40 %)
    SELECT h.customer_id, h.branch_id, h.segment, 4, 8,
           greatest(h.signup_date, DATE '2024-03-01')
             + floor(power(afribank_gen.u('a' || h.customer_id || ':mobd'), 1.3)
                     * (h.snap - greatest(h.signup_date, DATE '2024-03-01')))::int
    FROM holders h WHERE afribank_gen.u('a' || h.customer_id || ':mob') < 0.40
)
SELECT row_number() OVER (ORDER BY customer_id, ord) AS account_id, cand.*
FROM cand;

INSERT INTO accounts (account_id, account_number, customer_id, product_id, branch_id, opened_on, closed_on, status)
SELECT a.account_id,
       'AF' || lpad(a.branch_id::text, 2, '0') || lpad(a.account_id::text, 8, '0'),
       a.customer_id, a.product_id, a.branch_id, a.opened_on,
       CASE WHEN s.closing THEN a.opened_on + 30 + floor(afribank_gen.u('a' || a.account_id || ':cld')
                                                          * (DATE '2026-06-30' - a.opened_on - 30))::int END,
       CASE WHEN s.closing THEN 'closed' WHEN s.dormant THEN 'dormant' ELSE 'active' END
FROM afribank_gen.acc a
CROSS JOIN LATERAL (
    SELECT (afribank_gen.u('a' || a.account_id || ':st') < 0.05 AND a.opened_on < DATE '2026-02-28') AS closing,
           (afribank_gen.u('a' || a.account_id || ':st') BETWEEN 0.05 AND 0.15 AND a.opened_on < DATE '2025-05-31') AS dormant
) s;

-- fenêtre d'activité de chaque compte
CREATE TABLE afribank_gen.window AS
SELECT a.account_id, a.product_id, p.category, p.monthly_fee, c.segment,
       greatest(a.opened_on, DATE '2024-01-01') AS w_start,
       CASE WHEN a.status = 'closed'  THEN a.closed_on
            WHEN a.status = 'dormant' THEN least(DATE '2025-06-29',
                                                 a.opened_on + 30 + floor(afribank_gen.u('w' || a.account_id)
                                                     * greatest(0, DATE '2025-06-29' - a.opened_on - 30))::int)
            ELSE DATE '2026-06-30' END AS w_end,
       0.3 + 1.4 * afribank_gen.u('act' || a.account_id) AS activity
FROM accounts a
JOIN products p  ON p.product_id = a.product_id
JOIN customers c ON c.customer_id = a.customer_id;

-- =====================================================================
-- 6. TRANSACTIONS
-- =====================================================================
CREATE TABLE afribank_gen.tx AS
WITH months AS (
    SELECT w.*, m::date AS m_start, (m + INTERVAL '1 month - 1 day')::date AS m_end,
           (date_part('year', m) - 2024) * 12 + date_part('month', m) AS m_idx,
           date_part('month', m)::int AS mon
    FROM afribank_gen.window w
    CROSS JOIN LATERAL generate_series(date_trunc('month', w.w_start), date_trunc('month', w.w_end), INTERVAL '1 month') m
    WHERE w.w_end >= w.w_start
), rates AS (
    SELECT mo.*,
           greatest(mo.w_start, mo.m_start) AS lo,
           least(mo.w_end, mo.m_end)        AS hi,
           (CASE mo.category
                WHEN 'current_account' THEN CASE mo.segment WHEN 'retail' THEN 1.0 WHEN 'professional' THEN 2.4 ELSE 4.0 END
                WHEN 'savings'         THEN 0.5
                WHEN 'card'            THEN 1.6
                WHEN 'mobile'          THEN 0.8 + 0.05 * greatest(0, mo.m_idx - 3)   -- adoption progressive
            END)
           * CASE mo.mon WHEN 12 THEN 1.35 WHEN 1 THEN 0.85 WHEN 9 THEN 1.15 ELSE 1.0 END  -- saisonnalité
           * (1 + 0.006 * mo.m_idx)                                                        -- croissance
           * mo.activity
           * (least(mo.w_end, mo.m_end) - greatest(mo.w_start, mo.m_start) + 1)::numeric
             / (mo.m_end - mo.m_start + 1)                                                 -- mois partiel
           AS lambda
    FROM months mo
)
SELECT r.account_id, r.category, r.segment, r.lo, r.hi, r.m_idx, s.n,
       'tx:' || r.account_id || ':' || r.m_idx || ':' || s.n || ':' AS k
FROM rates r
CROSS JOIN LATERAL generate_series(1, floor(r.lambda + afribank_gen.u('cnt' || r.account_id || ':' || r.m_idx))::int) s(n)
WHERE r.hi >= r.lo;

CREATE TABLE afribank_gen.tx2 AS
SELECT t.*,
       (t.lo + floor(afribank_gen.u(t.k || 'day') * (t.hi - t.lo + 1))::int) AS d,
       CASE t.category
           WHEN 'current_account' THEN
               CASE WHEN x < 0.28 THEN 'deposit' WHEN x < 0.55 THEN 'withdrawal'
                    WHEN x < 0.72 THEN 'transfer_in' ELSE 'transfer_out' END
           WHEN 'savings' THEN
               CASE WHEN x < 0.60 THEN 'deposit' WHEN x < 0.78 THEN 'withdrawal' ELSE 'transfer_in' END
           WHEN 'card' THEN
               CASE WHEN x < 0.85 THEN 'card_payment' ELSE 'withdrawal' END
           ELSE
               CASE WHEN x < 0.70 THEN 'mobile_money' WHEN x < 0.85 THEN 'transfer_out' ELSE 'transfer_in' END
       END AS transaction_type
FROM afribank_gen.tx t
CROSS JOIN LATERAL (SELECT afribank_gen.u(t.k || 'type') AS x) xx;

CREATE TABLE afribank_gen.tx3 AS
SELECT t.*,
       CASE
           WHEN t.category = 'mobile' AND t.transaction_type = 'mobile_money'
               THEN CASE WHEN c < 0.85 THEN 'mobile_app' ELSE 'agent' END
           WHEN t.category = 'mobile' THEN 'mobile_app'
           WHEN t.transaction_type = 'card_payment'
               THEN CASE WHEN c < 0.70 THEN 'pos' ELSE 'web' END
           WHEN t.transaction_type = 'deposit'
               THEN CASE WHEN c < 0.50 THEN 'branch' WHEN c < 0.85 THEN 'agent' ELSE 'atm' END
           WHEN t.transaction_type = 'withdrawal'
               THEN CASE WHEN c < 0.55 THEN 'atm' WHEN c < 0.85 THEN 'branch' ELSE 'agent' END
           -- virements : le numérique progresse avec le temps
           ELSE CASE WHEN c < 0.45 - 0.008 * t.m_idx THEN 'branch'
                     WHEN c < 0.70 THEN 'web' ELSE 'mobile_app' END
       END AS channel
FROM afribank_gen.tx2 t
CROSS JOIN LATERAL (SELECT afribank_gen.u(t.k || 'chan') AS c) cc;

CREATE TABLE afribank_gen.tx4 AS
SELECT t.account_id, t.transaction_type, t.channel, t.k,
       (t.d + make_interval(
            hours => CASE WHEN t.channel IN ('branch', 'agent') THEN 8 + floor(afribank_gen.u(t.k || 'h') * 9)::int
                          WHEN t.channel = 'atm' THEN 6 + floor(afribank_gen.u(t.k || 'h') * 17)::int
                          ELSE floor(power(afribank_gen.u(t.k || 'h'), 0.8) * 24)::int END,
            mins  => floor(afribank_gen.u(t.k || 'mi') * 60)::int,
            secs  => floor(afribank_gen.u(t.k || 's') * 60)::int))::timestamp AS transaction_date,
       greatest(1.00, round((
           CASE t.transaction_type
               WHEN 'deposit'      THEN CASE t.segment WHEN 'retail' THEN 120 WHEN 'professional' THEN 450 ELSE 1800 END
               WHEN 'withdrawal'   THEN CASE t.segment WHEN 'retail' THEN  80 WHEN 'professional' THEN 300 ELSE 1200 END
               WHEN 'transfer_in'  THEN CASE t.segment WHEN 'retail' THEN 150 WHEN 'professional' THEN 600 ELSE 2500 END
               WHEN 'transfer_out' THEN CASE t.segment WHEN 'retail' THEN 100 WHEN 'professional' THEN 400 ELSE 2000 END
               WHEN 'card_payment' THEN CASE t.segment WHEN 'retail' THEN  35 ELSE 70 END
               ELSE                     CASE t.segment WHEN 'sme' THEN 40 ELSE 12 END
           END * exp(0.7 * afribank_gen.n(t.k || 'amt')))::numeric, 2)) AS amount,
       CASE WHEN f < (CASE WHEN t.channel = 'mobile_app' AND t.d < DATE '2024-09-01' THEN 0.09 ELSE 0.025 END)
                 THEN 'failed'
            WHEN f > 0.99 THEN 'cancelled'
            ELSE 'completed' END AS status
FROM afribank_gen.tx3 t
CROSS JOIN LATERAL (SELECT afribank_gen.u(t.k || 'fail') AS f) ff;

-- les frais mensuels de tenue de compte (le dernier jour du mois, 23 h 59)
CREATE TABLE afribank_gen.fees AS
SELECT w.account_id, 'fee'::text AS transaction_type, 'system'::text AS channel,
       'fee:' || w.account_id || ':' || m AS k,
       (date_trunc('month', m) + INTERVAL '1 month' - INTERVAL '1 minute')::timestamp AS transaction_date,
       w.monthly_fee::numeric(14,2) AS amount,
       'completed'::text AS status
FROM afribank_gen.window w
CROSS JOIN LATERAL generate_series(date_trunc('month', w.w_start), date_trunc('month', w.w_end), INTERVAL '1 month') m
WHERE w.monthly_fee > 0
  AND w.w_end >= w.w_start
  AND (date_trunc('month', m) + INTERVAL '1 month' - INTERVAL '1 day')::date <= w.w_end;

INSERT INTO transactions (transaction_id, account_id, transaction_date, transaction_type, channel, amount, status)
SELECT 100000 + row_number() OVER (ORDER BY transaction_date, account_id, k),
       account_id, transaction_date, transaction_type, channel, amount, status
FROM (
    SELECT account_id, transaction_type, channel, k, transaction_date, amount, status FROM afribank_gen.tx4
    UNION ALL
    SELECT account_id, transaction_type, channel, k, transaction_date, amount, status FROM afribank_gen.fees
) all_tx;

-- =====================================================================
-- 7. CRÉDITS
-- =====================================================================
CREATE TABLE afribank_gen.ln AS
WITH elig AS (
    SELECT c.customer_id, c.segment, c.branch_id, a.opened_on
    FROM customers c
    JOIN accounts a ON a.customer_id = c.customer_id
    JOIN products p ON p.product_id = a.product_id AND p.category = 'current_account'
    WHERE afribank_gen.u('loan' || c.customer_id) < CASE c.segment WHEN 'retail' THEN 0.17 ELSE 0.40 END
), chosen AS (
    SELECT e.*,
           CASE e.segment
               WHEN 'sme' THEN 11
               WHEN 'professional' THEN CASE WHEN x < 0.45 THEN 9 WHEN x < 0.75 THEN 10 ELSE 11 END
               ELSE CASE WHEN x < 0.70 THEN 9 WHEN x < 0.90 THEN 10 ELSE 12 END
           END AS product_id,
           greatest(e.opened_on + 30, DATE '2024-01-02')
             + floor(afribank_gen.u('ld' || e.customer_id) * (DATE '2026-05-31' - greatest(e.opened_on + 30, DATE '2024-01-02')))::int
             AS disbursed_on
    FROM elig e
    CROSS JOIN LATERAL (SELECT afribank_gen.u('lp' || e.customer_id) AS x) xx
    WHERE greatest(e.opened_on + 30, DATE '2024-01-02') <= DATE '2026-05-31'
)
SELECT row_number() OVER (ORDER BY disbursed_on, customer_id) AS loan_id, ch.*,
       CASE WHEN afribank_gen.u('prof' || ch.customer_id) < 0.75 THEN 'good'
            WHEN afribank_gen.u('prof' || ch.customer_id) < 0.92 THEN 'irregular'
            ELSE 'bad' END AS profile
FROM chosen ch;

INSERT INTO loans (loan_id, customer_id, product_id, branch_id, loan_officer_id, principal_amount,
                   interest_rate, term_months, disbursed_on, status)
SELECT l.loan_id, l.customer_id, l.product_id, l.branch_id,
       (SELECT e.employee_id FROM employees e
         WHERE e.branch_id = l.branch_id AND e.job_title = 'loan_officer'
         ORDER BY afribank_gen.u('lo' || l.loan_id || ':' || e.employee_id) LIMIT 1),
       round((CASE l.product_id
                  WHEN 9  THEN 500   + afribank_gen.u('pa' || l.loan_id) * 7500
                  WHEN 10 THEN 5000  + afribank_gen.u('pa' || l.loan_id) * 25000
                  WHEN 11 THEN 10000 + power(afribank_gen.u('pa' || l.loan_id), 2) * 140000
                  ELSE         30000 + afribank_gen.u('pa' || l.loan_id) * 170000 END / 50))::numeric * 50,
       round((p.interest_rate + (afribank_gen.u('ir' || l.loan_id) - 0.5) * 3)::numeric, 2),
       (CASE l.product_id
            WHEN 9  THEN ARRAY[12, 24, 36]
            WHEN 10 THEN ARRAY[36, 48, 60]
            WHEN 11 THEN ARRAY[12, 24, 36, 48]
            ELSE         ARRAY[120, 180, 240] END)[1 + floor(afribank_gen.u('tm' || l.loan_id) *
                CASE WHEN l.product_id IN (11) THEN 4 ELSE 3 END)::int],
       l.disbursed_on,
       'current'   -- recalculé plus bas à partir des remboursements
FROM afribank_gen.ln l
JOIN products p ON p.product_id = l.product_id;

-- =====================================================================
-- 8. ÉCHÉANCES ET REMBOURSEMENTS
-- =====================================================================
CREATE TABLE afribank_gen.sched AS
SELECT l.loan_id, g.n AS installment_no,
       (l.disbursed_on + make_interval(months => g.n))::date AS due_date,
       round((l.principal_amount * (l.interest_rate / 1200)
              / (1 - power(1 + l.interest_rate / 1200, -l.term_months)))::numeric, 2) AS amount_due,
       gl.profile,
       'p:' || l.loan_id || ':' || g.n || ':' AS k,
       2 + floor(afribank_gen.u('stop' || l.loan_id) * 8)::int AS stop_after
FROM loans l
JOIN afribank_gen.ln gl ON gl.loan_id = l.loan_id
CROSS JOIN LATERAL generate_series(1, l.term_months) g(n)
WHERE (l.disbursed_on + make_interval(months => g.n))::date
      <= (DATE '2026-06-30' + INTERVAL '1 month')::date;   -- échéances passées + la prochaine

CREATE TABLE afribank_gen.pay AS
SELECT s.*,
       CASE
           WHEN s.due_date > DATE '2026-06-30' THEN 'upcoming'
           WHEN s.profile = 'bad' AND s.installment_no > s.stop_after THEN 'missed'
           WHEN s.profile = 'irregular' AND afribank_gen.u(s.k || 'b') < 0.05 THEN 'missed'
           WHEN afribank_gen.u(s.k || 'b') < CASE s.profile WHEN 'good' THEN 0.03 WHEN 'irregular' THEN 0.38 ELSE 0.30 END
               THEN 'late'
           ELSE 'paid'
       END AS raw_status
FROM afribank_gen.sched s;

INSERT INTO loan_payments (payment_id, loan_id, installment_no, due_date, amount_due, payment_date, amount_paid, status)
SELECT 500000 + row_number() OVER (ORDER BY p.loan_id, p.installment_no),
       p.loan_id, p.installment_no, p.due_date, p.amount_due,
       CASE WHEN st = 'paid' THEN pd WHEN st = 'late' THEN pd END,
       CASE WHEN st = 'paid' THEN p.amount_due
            WHEN st = 'late' THEN CASE WHEN afribank_gen.u(p.k || 'part') < 0.10
                                       THEN round(p.amount_due * (0.4 + 0.5 * afribank_gen.u(p.k || 'pp'))::numeric, 2)
                                       ELSE p.amount_due END END,
       st
FROM afribank_gen.pay p
CROSS JOIN LATERAL (
    SELECT CASE p.raw_status
               WHEN 'paid' THEN p.due_date - floor(afribank_gen.u(p.k || 'd') * 6)::int
                                           + floor(afribank_gen.u(p.k || 'd2') * 4)::int
               WHEN 'late' THEN p.due_date + 6 + floor(afribank_gen.u(p.k || 'd') * 40)::int
           END AS pd
) dd
CROSS JOIN LATERAL (
    -- un paiement en retard qui tomberait après le 30 juin n'a pas encore eu lieu : il est manqué
    SELECT CASE WHEN p.raw_status = 'late' AND dd.pd > DATE '2026-06-30' THEN 'missed'
                ELSE p.raw_status END AS st
) s2;

-- statut de chaque crédit, déduit de ses remboursements
UPDATE loans l SET status = x.new_status
FROM (
    SELECT lp.loan_id,
           CASE
               WHEN count(*) FILTER (WHERE lp.status = 'missed') >= 3 THEN 'defaulted'
               WHEN max(lp.installment_no) FILTER (WHERE lp.status IN ('paid', 'late')) = max(lo.term_months)
                    AND count(*) FILTER (WHERE lp.status = 'missed') = 0 THEN 'repaid'
               WHEN count(*) FILTER (WHERE lp.status IN ('missed', 'late')
                                       AND lp.due_date > DATE '2026-04-30') > 0 THEN 'late'
               ELSE 'current'
           END AS new_status
    FROM loan_payments lp
    JOIN loans lo ON lo.loan_id = lp.loan_id
    GROUP BY lp.loan_id
) x
WHERE x.loan_id = l.loan_id;

-- =====================================================================
-- Nettoyage du générateur
-- =====================================================================
DROP SCHEMA afribank_gen CASCADE;
ANALYZE;

-- Vérification rapide : le nombre de lignes par table
SELECT 'branches' AS table_name, count(*) AS rows FROM branches
UNION ALL SELECT 'products', count(*) FROM products
UNION ALL SELECT 'employees', count(*) FROM employees
UNION ALL SELECT 'customers', count(*) FROM customers
UNION ALL SELECT 'accounts', count(*) FROM accounts
UNION ALL SELECT 'transactions', count(*) FROM transactions
UNION ALL SELECT 'loans', count(*) FROM loans
UNION ALL SELECT 'loan_payments', count(*) FROM loan_payments;
