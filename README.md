# E-commerce Customer Retention, Cohort Analysis & RFM Segmentation

> **End-to-end customer retention, cohort analysis, and RFM segmentation pipeline for data-driven CRM budget allocation.**  
> **Dataset:** Online Retail II (UCI, `2009-12-01` → `2011-12-09`) | **Snapshot Date:** `2011-12-10`  
> **Tech Stack:** `PostgreSQL (SQL)` → `Python (pandas, numpy, matplotlib, seaborn, scikit-learn)` → `Power BI (Star Schema & DAX)`  
> **Docs:** [Full Technical Report](docs/report.md) | [Power BI Architecture & DAX](powerbi/README.md)

---

## 1. Key Findings & Business Impact

Phân tích trên **1,067,371 giao dịch thô** (sau làm sạch còn **36,594 đơn hợp lệ** của **5,852 khách hàng**, doanh thu thuần **£17.07M**) chỉ ra 4 đòn bẩy kinh doanh chính cho đội CRM:

1. **Tăng trưởng phụ thuộc vào khách quay lại trong khi Acquisition hụt nhịp:** Năm 2011 (`2011-01` → `2011-11`), **Returning Customers** chiếm **`86.91%`** lượt khách hoạt động và **`90.89%`** doanh thu (đỉnh `1,660` khách vào `2011-11`), tỷ lệ Repeat 24 tháng đạt **`72.35%`** — nhưng **New Customers** bình quân giảm **`-51.1%` YoY** (`137.2` vs `280.3`/tháng). → [Xem phân tích Lifecycle](docs/report.md#21-monthly-new-vs-returning-customers)
2. **Ngưỡng Lapsed 90 ngày phản ứng quá trễ:** Chu kỳ mua lại (**Purchase Interval**, `SQL LAG`) lệch phải mạnh (**Median `25–32d`** vs **Average `52.12–59.29d`**); `75%` cặp đơn mua lại trước ngày **`62–70`** và `80%` trước ngày **`78–88`** → thay ngưỡng 90 ngày bằng cảnh báo 2 tầng **Pre-Lapsed (`62–70d`)** và **Lapsed (`78–88d`)**. → [Xem phân tích Purchase Interval](docs/report.md#22-purchase-interval-and-lapsed-threshold)
3. **Điểm gãy giữ chân lớn nhất nằm ở `M0 → M1`:** Weighted Cohort Retention (*Ratio of Sums*, loại tháng partial `2011-12`) rơi từ `100.0%` xuống **`23.34%`** tại M1 (`-76.66 pp`), sau đó ổn định quanh **`19.4%–25.0%`** suốt M2–M12 → ưu tiên chuỗi **Post-Purchase Onboarding** (Ngày 7 & Ngày 25) nhằm nâng M1 Retention thêm `+3–5 pp`. → [Xem Cohort Heatmap](docs/report.md#23-cohort-retention-matrix)
4. **Pareto cực mạnh & cơ hội Win-back `£1.84M`:** `Champions` (`21.50%` khách) đóng góp **`67.85%` doanh thu (`£11.58M`, CLV `£9,206.20`)**; `At Risk` (`900` khách = `15.38%`, CLV `£2,042.01`, `Med R = 334d`) nắm **`£1.84M` (`10.77%`)** cần ưu tiên Win-back số 1, còn `Hibernating` (`31.78%` khách / `3.56%` doanh thu) nên cắt khỏi Paid Retargeting. → [Xem phân tích RFM & K-Means](docs/report.md#24-rfm-segmentation-and-historical-revenue-clv)

| Key Metric (24M Observation Window) | Giá trị |
|---|---:|
| **Total Net Revenue** (`36,594` valid orders) | **`£17,068,582.72`** |
| **Active Customers / 24M Repeat Rate** | **`5,852`** / **`72.35%`** (`4,234` repeat) |
| **Overall AOV / Historical Revenue CLV** (*Ratio of Sums*) | **`£466.43`** / **`£2,916.71`** |
| **Data-Driven CRM Triggers** (P75 / P80) | **Pre-Lapsed `62–70d`** / **Lapsed `78–88d`** |
| **At-Risk Revenue Exposure** (`900` customers) | **`£1,837,804.72`** (`10.77%`) |

> *Chi tiết quy tắc làm sạch dữ liệu (`1,067,371` → `776,579` dòng sản phẩm hợp lệ = `72.76%`), kiểm chứng grain và Data Quality Audit Waterfall xem tại [Methodology & Data Quality Audit](docs/report.md#1-methodology-and-data-quality-audit).*

---

## 2. Interactive Power BI Dashboard

Dashboard gồm 2 trang (`21` visuals, `41` DAX measures chuẩn *Ratio of Sums* và giữ nguyên `BLANK()` cho ô Cohort chưa đủ `Observation Window`). File [`Ecommerce_Retention_RFM.pbip`](powerbi/Ecommerce_Retention_RFM.pbip) là **source of truth** quản lý bằng Git (TMDL + PBIR); [`Ecommerce_Retention_RFM.pbix`](powerbi/Ecommerce_Retention_RFM.pbix) là bản đóng gói sẵn dữ liệu sạch để mở xem nhanh 1-click. Xem chi tiết Star Schema & kiến trúc DAX tại [Power BI Documentation](powerbi/README.md).

### Page 1 — Customer Lifecycle & Cohort Retention
![Power BI Page 1 — Customer Lifecycle & Cohort Retention](powerbi/screenshots/page1_lifecycle_cohort.png)

### Page 2 — RFM Segmentation, Historical CLV & CRM Action Plan
![Power BI Page 2 — RFM Segmentation & CRM Action Plan](powerbi/screenshots/page2_rfm_action_plan.png)

### Semantic Model — Star Schema (Single-Direction `1:*`, Zero Fan-out)
![Power BI Star Schema Data Model](powerbi/screenshots/model_star_schema.png)

---

## 3. CRM Action Plan Summary

**Đề xuất phân bổ ngân sách CRM:** `50%` Retention & VIP (`Champions` + `Loyal`) | `35%` Win-back (`At Risk`) | `15%` Repeat Activation (`Potential Loyalists`) | `~0%` Paid Ads (`Hibernating`).

| RFM Segment | % Khách / % DT | Historical CLV | Ưu tiên | Trọng tâm hành động & KPI mục tiêu |
|---|---:|---:|---|---|
| **Champions** (`1,258`) | `21.5%` / `67.9%` | `£9,206.20` | **P1 — Protect** | Account Manager B2B, Q4 early-access & Referral *(không giảm giá sâu)* → 90d Retention `>= 85%` |
| **At Risk** (`900`) | `15.4%` / `10.8%` | `£2,042.01` | **P1 — Win-back** | Email theo SKU cũ + Telesales top 200 (`M > £2,500`), ưu đãi 14 ngày → Recovered `£180K–£275K` |
| **Loyal Customers** (`1,322`) | `22.6%` / `15.2%` | `£1,966.19` | **P2 — Grow** | Cross-sell combo & nhắc tái đặt hàng trước mốc `62–70d` → AOV Lift `+8–10%` |
| **Potential Loyalists** (`512`) | `8.8%` / `2.6%` | `£865.65` | **P2 — Activate** | Onboarding + voucher đơn kế tiếp trong `25–45d` (AOV `£564.60`) → 60d Repeat `+5 pp` |
| **Hibernating** (`1,860`) | `31.8%` / `3.6%` | `£326.27` | **P3 — Suppress** | 01 email tự động chi phí thấp; **cắt Paid Retargeting** sau 14 ngày → Cost/Reactivated `< £38` |

> *Xem chi tiết kịch bản kênh, ưu đãi và đo lường A/B test tại [CRM Action Plan & Budget Allocation](docs/report.md#4-crm-action-plan-and-budget-allocation).*

---

## 4. Scope & Key Limitations

- **Historical Revenue CLV:** Dữ liệu không có COGS và Marketing Spend/CAC nên chưa tính được Net Profit CLV hay LTV:CAC.
- **Thiếu định danh khách hàng (`22.03%` sau deduplicate / `22.77%` raw):** `235,151` dòng thiếu `customer_id` được loại khỏi phân tích Retention & RFM.
- **Biên thời gian & phạm vi mô hình:** `2011-12` là partial month (đến `09/12/2011`), `2009-12` chịu left-censoring, và RFM phản ánh hành vi quá khứ tại `2011-12-10` (không phải mô hình dự báo). Xem đầy đủ tại [Limitations & Next Steps](docs/report.md#5-limitations-and-next-steps).

---

## 5. Project Structure & How to Reproduce

```text
ecommerce-customer-retention-rfm/
├── data/
│   ├── raw/                                  # Đặt Online Retail II (UCI) tại đây (gitignored)
│   └── processed/                            # 10 bảng CSV sạch chuẩn hóa cho Python & Power BI
├── sql/
│   ├── 00_load_data.sql                      # Staging DDL & lệnh \copy nạp CSV (PostgreSQL)
│   ├── 01_data_cleaning.sql                  # DQ Audit waterfall, Valid Order Rule, clean_orders
│   ├── 02_lifecycle_kpi.sql                  # Full-history First Purchase, Lifecycle, LAG Interval
│   └── 03_cohort_matrix.sql                  # Cohort Retention Matrix với NULL maturity
├── notebooks/
│   └── 01_rfm_clustering_clv.ipynb           # RFM, ties handling, K-Means, CLV & 6 biểu đồ 300 dpi
├── powerbi/
│   ├── Ecommerce_Retention_RFM.pbip          # Power BI Project — source of truth (TMDL + PBIR)
│   ├── Ecommerce_Retention_RFM.pbix          # Bản đóng gói sẵn dữ liệu sạch (xem nhanh 1-click)
│   ├── Ecommerce_Retention_RFM.SemanticModel/# Star Schema, Power Query M, DimDate & 41 DAX Measures
│   ├── Ecommerce_Retention_RFM.Report/       # PBIR 2 trang (21 visuals + ExecutiveCleanTheme)
│   ├── screenshots/                          # Ảnh chụp 2 trang Dashboard & mô hình Star Schema
│   └── README.md                             # Kiến trúc Star Schema, quy tắc DAX & hướng dẫn refresh
├── images/                                   # 6 biểu đồ phân tích 300 dpi nhúng trong docs/report.md
├── docs/
│   └── report.md                             # Báo cáo phân tích & kỹ thuật đầy đủ
├── requirements.txt
└── README.md
```

### Reproducibility

> Toàn bộ **10 file CSV sạch** đã có sẵn trong `data/processed/` để chạy trực tiếp Bước 2 và Bước 3 mà không cần tải file thô (~105 MB).

1. **Tái lập tầng SQL *(Tùy chọn — PostgreSQL 16+)*:** Tải [Online Retail II (UCI)](https://archive.ics.uci.edu/dataset/502/online+retail+ii), gộp 2 sheet thành `data/raw/online_retail_II.csv` (9 cột: `invoice, stock_code, description, quantity, invoice_date, price, customer_id, country, source_sheet`), bỏ comment dòng `\copy` trong [sql/00_load_data.sql](sql/00_load_data.sql) rồi chạy tuần tự:
   ```bash
   psql -d <your_db> -f sql/00_load_data.sql
   psql -d <your_db> -f sql/01_data_cleaning.sql
   psql -d <your_db> -f sql/02_lifecycle_kpi.sql
   psql -d <your_db> -f sql/03_cohort_matrix.sql
   ```
2. **Chạy phân tích Python (RFM, K-Means, CLV & xuất 6 biểu đồ):**
   ```bash
   pip install -r requirements.txt
   python -m nbconvert --to notebook --execute --inplace notebooks/01_rfm_clustering_clv.ipynb
   ```
3. **Mở Power BI Dashboard:** Mở trực tiếp [powerbi/Ecommerce_Retention_RFM.pbix](powerbi/Ecommerce_Retention_RFM.pbix) để xem nhanh, hoặc mở mã nguồn [powerbi/Ecommerce_Retention_RFM.pbip](powerbi/Ecommerce_Retention_RFM.pbip) và cập nhật tham số `DataFolderPath` theo hướng dẫn tại [powerbi/README.md](powerbi/README.md#4-how-to-open-and-refresh-locally).
