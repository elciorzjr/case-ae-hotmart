## Exercício 1 — SQL Analítico (Faturamento)

### Objetivo

As perguntas a serem respondidas são:

1. Quais são os **50 maiores produtores em faturamento no ano de 2021**?
2. Quais são os **2 produtos que mais faturaram de cada produtor**?

---

### Modelo de Dados Utilizado

As consultas foram construídas com base nas seguintes tabelas:

* **purchase**: informações da compra e do produtor
* **product_item**: detalhes dos itens comprados (produto e valor)

---

### Premissas e Regras Consideradas

* Apenas compras com status **`APROVADA`** são consideradas no cálculo de faturamento
* O faturamento foi calculado considerando a multiplicação entre `item_quantity` e `purchase_value`, garantindo que compras com múltiplas unidades do mesmo item sejam corretamente contabilizadas.
* O recorte temporal de 2021 foi feito com base na coluna `order_date`

### Considerações Finais

As consultas podem ser encontradas na pasta **exercicio-1**. Foram estruturadas de forma modular, utilizando CTEs para facilitar a leitura e manutenção. A solução prioriza clareza, aderência às regras de negócio e boas práticas de SQL analítico.

# GMV Daily – Case de Modelagem e ETL Analítico (Exercício 2)

## 1. Visão Geral do Desafio

Este projeto tem como objetivo construir uma **tabela analítica histórica, imutável e rastreável** que disponibilize o **GMV (Gross Merchandising Value) diário por subsidiária**, a partir de eventos transacionais que podem chegar de forma **assíncrona** e sofrer **reprocessamentos completos**, inclusive alterando dados do passado.

O GMV é definido como a **soma do valor das transações cujo pagamento foi efetuado**, identificado pela presença da coluna `release_date`.

A solução foi desenhada para:

* Garantir **consistência histórica**
* Permitir **navegação temporal** ("como o dado era visto em um determinado momento")
* Facilitar o consumo por usuários **sem conhecimento avançado em SQL**

---

## 2. Fontes de Dados (Eventos)

A solução consome três tabelas de eventos:

### 🔹 `purchase`

Contém as informações principais da compra, incluindo o status de pagamento.

* Apenas registros com `release_date` preenchido são considerados para o GMV.

### 🔹 `product_item`

Representa os itens associados à compra, incluindo valor e quantidade.

### 🔹 `purchase_extra_info`

Contém informações complementares da compra, como a **subsidiária**.

> Observação: Os eventos podem chegar em dias diferentes, mas sempre existirão registros equivalentes para uma mesma compra.

---

## 3. Conceitos-Chave da Modelagem

### 3.1 Data de Negócio vs Data de Processamento

* **business_date**: data da compra (derivada de `release_date`)
* **processing_date**: data lógica de processamento do ETL (D-1)

Essa separação é fundamental para garantir **rastreabilidade histórica**.

---

### 3.2 Estratégia de Histórico – SCD Type 2

A tabela final utiliza o padrão **Slowly Changing Dimension – Type 2 (SCD2)** para manter o histórico das mudanças no GMV.

Cada registro possui:

* `valid_from`: data a partir da qual o valor é válido
* `valid_to`: data até a qual o valor é válido
* `is_current`: indica se o registro é o valor corrente

Quando um reprocessamento altera o GMV de uma data passada:

* O registro atual é **fechado** (`valid_to` ajustado)
* Um novo registro é inserido

> Nenhum dado histórico é sobrescrito.

---

## 4. Tabela Final – `gmv_daily`

### 4.1 Estrutura Lógica

A tabela final representa um **snapshot diário do GMV por subsidiária**, com histórico completo.

Principais colunas:

* `business_date`
* `subsidiary`
* `gmv_value`
* `valid_from`
* `valid_to`
* `is_current`

---

### 4.2 DDL da Tabela

```sql
CREATE TABLE gmv_daily (
    business_date DATE,
    subsidiary STRING,
    gmv_value DECIMAL(18,2),
    valid_from DATE,
    valid_to DATE,
    is_current BOOLEAN
)
USING DELTA
PARTITIONED BY (business_date)
LOCATION '/lake/gmv_daily';
```

---

## 5. ETL – Visão Geral do Fluxo

O ETL é executado diariamente e segue os passos abaixo:

1. Leitura das tabelas de eventos (`purchase`, `product_item`, `purchase_extra_info`)
2. Filtro de compras com pagamento confirmado (`release_date IS NOT NULL`)
3. Join dos eventos (dados assíncronos)
4. Tratamento de dados faltantes
5. Cálculo do GMV diário por subsidiária (snapshot)
6. Aplicação do **SCD Type 2** via `MERGE INTO`
7. Otimização física da tabela

Todos os eventos são considerados **gatilhos de atualização**.

---

### 5.1 Exemplo do Dataset Final Populado

Abaixo está um exemplo simplificado de como os dados ficam armazenados na tabela `gmv_daily`, ilustrando o comportamento histórico (SCD Type 2):

| business_date | subsidiary       | gmv_value | valid_from | valid_to   | is_current |
| ------------- | -------------    | --------- | ---------- | ---------- | ---------- |
| 2023-01-10    | nacional         | 10000.00  | 2023-02-01 | 2023-02-04 | false      |
| 2023-01-10    | nacional         | 10500.00  | 2023-02-05 | 9999-12-31 | true       |
| 2023-01-11    | nacional         | 8000.00   | 2023-02-01 | 9999-12-31 | true       |
| 2023-01-10    | internacional    | 4200.00   | 2023-02-01 | 9999-12-31 | true       |

### Como interpretar esse exemplo

* Para a data **2023-01-10 / nacional**, houve uma correção de GMV devido à chegada tardia de eventos.
* O valor **10.000** era o GMV conhecido entre **01/02 e 04/02**.
* A partir de **05/02**, o valor correto passou a ser **10.500**.
* Nenhum registro foi sobrescrito: o histórico foi preservado.

---

## 6. Consulta aos Dados

### 6.1 GMV Corrente (Visão Atual)

Consulta simples para usuários não técnicos:

```sql
SELECT
    business_date,
    subsidiary,
    gmv_value
FROM gmv_daily
WHERE is_current = true
ORDER BY business_date, subsidiary;
```

---

### 6.2 GMV Histórico (Navegação Temporal)

Exemplo: *Qual era o GMV de Jan/2023 visto em 31/03/2023?*

```sql
SELECT
    business_date,
    subsidiary,
    gmv_value
FROM gmv_daily
WHERE business_date BETWEEN '2023-01-01' AND '2023-01-31'
  AND DATE '2023-03-31' BETWEEN valid_from AND valid_to;
```

Essa consulta retorna exatamente os valores **vigentes naquele momento do tempo**, mesmo que o GMV tenha sido corrigido posteriormente.

---

## 7. Qualidade dos Dados

A solução considera cenários reais de inconsistência:

* Valores nulos de `purchase_value` tratados com `COALESCE`
* Subsidiárias ausentes padronizadas como `"Não informado"`
* Reprocessamentos idempotentes via `MERGE`

---

## 8. Particionamento e Performance

* A tabela é **particionada por `business_date`**, facilitando consultas por período
* Utiliza **Delta Lake**, garantindo:

  * ACID
  * Time Travel
  * MERGE eficiente

Além disso, é aplicado:

```sql
OPTIMIZE gmv_daily
ZORDER BY (subsidiary);
```

Melhorando performance para consultas analíticas frequentes.

---

## 9. Tech Stack

* **Linguagem**: PySpark
* **Formato**: Delta Lake
* **Processamento**: Apache Spark
* **Orquestração**: Airflow ou Databricks Jobs
* **Camada Analítica**: SQL direto sobre Delta Lake

---

## 10. Conclusão

Esta solução entrega:

* Histórico imutável
* Rastreabilidade diária
* Reprocessamento seguro
* Facilidade de consumo
* Aderência total aos requisitos do enunciado

O design prioriza **clareza, consistência e padrões amplamente utilizados no mercado**, garantindo uma solução robusta e escalável.


