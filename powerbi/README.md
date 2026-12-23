# Power BI Dashboard — Customer Retention & RFM Analytics

> **Files:** [`Ecommerce_Retention_RFM.pbip`](Ecommerce_Retention_RFM.pbip) is the Git-tracked **source of truth** (TMDL + PBIR). [`Ecommerce_Retention_RFM.pbix`](Ecommerce_Retention_RFM.pbix) is a self-contained snapshot with processed data bundled for 1-click viewing.

## 1. Semantic Model (Star Schema)

Single-direction (`1 → *`) relationships prevent fan-out and ambiguous filter paths. `cohort_retention_long` is kept standalone to avoid semantic conflicts between `cohort_month` and `activity_month`.

```mermaid
erDiagram
    DimDate ||--o{ clean_orders : "Date -> order_date (1:*)"
    DimDate ||--o{ monthly_lifecycle_kpis : "Date -> order_month (1:*)"
    customer_rfm_segments ||--o{ clean_orders : "customer_id (1:*)"
    customer_rfm_segments ||--o{ purchase_intervals : "customer_id (1:*)"
    rfm_segment_summary ||--o{ customer_rfm_segments : "rfm_segment (1:*)"
```

| Table | Source (`data/processed/`) | Grain |
|---|---|---|
| `clean_orders` | `clean_orders.csv` | 1 valid invoice |
| `monthly_lifecycle_kpis` | `monthly_lifecycle_kpis.csv` | 1 active month (`order_month`) |
| `purchase_intervals` | `purchase_intervals.csv` | 1 consecutive repeat-order pair |
| `cohort_retention_long` | `cohort_retention_long.csv` | 1 `cohort_month` × `cohort_index` |
| `customer_rfm_segments` | `customer_rfm_segments.csv` | 1 unique `customer_id` |
| `rfm_segment_summary` | `rfm_segment_summary.csv` | 1 `rfm_segment` (sorted by `segment_sort_order`) |

## 2. DAX Architecture (41 Measures)

All **41 production DAX measures** live directly in [`_Measures.tmdl`](Ecommerce_Retention_RFM.SemanticModel/definition/tables/_Measures.tmdl) (grouped into 5 display folders: *Core Commercial*, *Lifecycle*, *Purchase Interval*, *Cohort Retention*, *RFM & CLV*):

- **Ratio of Sums:** All rates and averages (`AOV (GBP)`, `Historical Revenue CLV (GBP)`, `Returning Customer Share %`, `Repeat Customer Rate %`, `Cohort Retention Rate %`, `RFM Revenue Share %`) use `DIVIDE(SUM(num), SUM(denom))` — never average of ratios.
- **Cohort Maturity (`BLANK()` Preservation):** `Cohort Retention Rate %`, `Cohort Heatmap BgColor`, and `Cohort Heatmap FontColor` return `BLANK()` for immature observation windows so Power BI renders clean white cells instead of `0%`.
- **Safe Share Calculation with `SortByColumn`:** `RFM Customer Share %` and `RFM Revenue Share %` clear both `ALLSELECTED(rfm_segment_summary)` and `ALLSELECTED(customer_rfm_segments[rfm_segment])` so segment shares always sum to 100%.

## 3. Dashboard Pages (2 Pages, 21 Visuals)

1. **Page 1 — Customer Lifecycle & Cohort Retention:** Monthly New vs. Returning trend, 11-bucket Purchase Interval distribution (`0-9d`..`100d+`) with P80 Lapsed threshold, and Cohort Retention Matrix Heatmap (`is_partial_month` slicer for `2011-12`).
2. **Page 2 — RFM Segmentation & CRM Action Plan:** Pareto `% Customers` vs. `% Revenue`, Risk-vs-Value bubble map (`Median Recency` vs. `Historical CLV`), K-Means cluster cross-filter, and prioritized CRM Action Plan table.

## 4. How to Open and Refresh Locally

- **Quick preview (no setup):** Open [`Ecommerce_Retention_RFM.pbix`](Ecommerce_Retention_RFM.pbix) directly in Power BI Desktop.
- **Open & refresh `.pbip` source:**
  1. Open [`Ecommerce_Retention_RFM.pbip`](Ecommerce_Retention_RFM.pbip) in Power BI Desktop.
  2. Go to **Transform data → Edit parameters → `DataFolderPath`**, update the placeholder to your local absolute path to `data/processed/` (including trailing `\`), then click **Close & Apply → Refresh**.
