# Technical & Analytical Report — E-commerce Customer Retention & RFM

> **Navigation:** [← Back to README](../README.md) | [Analysis Notebook](../notebooks/01_rfm_clustering_clv.ipynb)  
> **Dataset:** Online Retail II (UCI, `2009-12-01` → `2011-12-09`) | **Snapshot Date:** `2011-12-10`

---

## 1. Methodology and Data Quality Audit

### Core Analytical Rules
- **Grain Discipline:** Mọi bảng được khóa grain trước khi tổng hợp hoặc nối bảng (`raw_online_retail` = `order_item`; `clean_orders` = `invoice`; `customer_rfm_segments` = `customer_id`). Đã xác minh **`0`** hóa đơn hợp lệ có nhiều hơn 1 `customer_id` hoặc nhiều hơn 1 ngày đặt hàng.
- **Full-History First Purchase Date:** Tính `first_purchase_date` và `cohort_month` trên toàn bộ lịch sử 24 tháng hợp lệ trước mọi bộ lọc kỳ báo cáo để không gán nhầm khách cũ thành `New`.
- **Cohort Maturity & Partial Month:** Giữ nguyên **`NULL`** (nền trắng) cho mọi ô chưa đủ `Observation Window` (tuyệt đối không điền `0%`). Gắn cờ `is_partial_month = TRUE` cho `2011-12` (dữ liệu kết thúc `2011-12-09 12:50:00`).
- **Ratio of Sums:** Mọi chỉ số tỷ lệ (`Retention %`, `Returning Share %`, `Repeat Rate`, `AOV`, `Historical CLV`) đều tính theo `SUM(tử) / SUM(mẫu)`, không dùng trung bình của các tỷ lệ.
- **Non-Predictive Scope:** RFM mô tả trạng thái hành vi hiện tại tại `Snapshot Date = 2011-12-10` để phân bổ ngân sách CRM, không phải mô hình dự báo.

### Data Quality Audit Waterfall (`sql/01_data_cleaning.sql`)

| Bước lọc | Quy tắc loại bỏ (Valid Order Rule) | Dòng bị loại | % Raw | Dòng còn lại | % Còn lại |
|---|---|---:|---:|---:|---:|
| **0. Raw Input** | Gộp 2 sheet (`Year 2009-2010`: `525,461` + `Year 2010-2011`: `541,910`) | `0` | `0.00%` | `1,067,371` | `100.00%` |
| **1. Exact Duplicates** | Trùng lặp toàn bộ 8 cột gốc (gồm phần giao thoa `01–09/12/2010` giữa 2 sheet) | `34,335` | `3.22%` | `1,033,036` | `96.78%` |
| **2. Missing Customer ID** | Giao dịch thiếu `customer_id` (`IS NULL` / rỗng) | `235,151` | `22.03%` | `797,885` | `74.75%` |
| **3. Cancelled Invoices** | Hóa đơn hủy / credit notes (`invoice LIKE 'C%'`) | `18,390` | `1.72%` | `779,495` | `73.03%` |
| **4. Invalid Qty/Price** | Giao dịch có `quantity <= 0` hoặc `price <= 0` | `70` | `0.01%` | `779,425` | `73.02%` |
| **5. Non-Product Codes** | 11 mã phí/điều chỉnh/test (`POST`, `M`, `C2`, `ADJUST`, `ADJUST2`, `BANK CHARGES`, `PADS`, `DOT`, `D`, `TEST001/002`) — *giữ lại `SP1002` (sản phẩm thật)* | `2,846` | `0.27%` | **`776,579`** | **`72.76%`** |

> Kiểm toán mã phi sản phẩm loại bỏ chính xác **`£306,221.55`** doanh thu không phải hàng hóa bán ra mà không xóa nhầm SKU thật `SP1002` (*KID'S CHALKBOARD/EASEL*).

---

## 2. Analytical Findings

### 2.1 Monthly New vs. Returning Customers

![Monthly Customer Lifecycle: New vs. Returning Customers](../images/01_lifecycle_new_vs_returning.png)

**Key Finding:** Cơ cấu doanh thu dịch chuyển mạnh sang tệp **Returning Customers** (đặc trưng mô hình B2B/Wholesale gifting có độ gắn bó cao), nhưng dòng **New Customers** suy giảm sâu trong năm 2011 — tạo rủi ro chạm trần tăng trưởng dài hạn nếu không bổ sung kênh Acquisition mới.

**Supporting Evidence:**
- Tổng kỳ 24 tháng ghi nhận `36,594` đơn hợp lệ từ `5,852` khách hàng (`4,234` khách mua `>= 2` đơn → **Repeat Customer Rate = `72.35%`**); đỉnh hoạt động đạt **`1,660` Active Customers** vào `2011-11` (`+3.4%` YoY so với `1,606` ở `2010-11`).
- Năm `2010` (12 tháng): Returning chiếm **`72.90%`** lượt khách và **`81.30%`** doanh thu; bình quân **`280.3`** New Customers/tháng.
- Năm `2011` (`2011-01` → `2011-11`, loại partial month `2011-12`): Returning tăng lên **`86.91%`** lượt khách và **`90.89%`** doanh thu, nhưng New Customers giảm **`-51.1%` YoY** xuống **`137.2`** khách/tháng (`2011-11` chỉ đạt `191` New vs `326` ở `2010-11`, giảm `-41.4%`).

**Recommendation:** Bảo vệ tệp Returning đang tạo `90.9%` doanh thu bằng CRM Retention, đồng thời triển khai chương trình **B2B Referral** từ nhóm `Champions` để kéo New Customers trở lại mốc `>= 200` khách/tháng trong Q1–Q2.

---

### 2.2 Purchase Interval and Lapsed Threshold

![Purchase Interval Distribution & Data-Driven Lapsed Threshold](../images/02_purchase_interval_distribution.png)

| Phạm vi tính toán (`SQL LAG`) | Cặp đơn | Khách lặp lại | Average | P25 | **Median (P50)** | **P75 (Pre-Lapsed)** | **P80 (Lapsed)** | P90 | Max |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **All consecutive orders** *(gồm `12.1%` đơn tách cùng ngày `0d`)* | `30,742` | `4,234` | `52.12d` | `7d` | **`25d`** | **`62d`** | **`78d`** | `136d` | `714d` |
| **Cross-day orders only** *(`interval_days > 0`)* | `27,026` | `4,179` | `59.29d` | `13d` | **`32d`** | **`70d`** | **`88d`** | `148d` | `714d` |

**Key Finding:** Phân phối chu kỳ mua lại lệch phải cực mạnh (đuôi kéo dài tới `714` ngày), khiến `Average` (`52.1–59.3d`) cao gần gấp đôi `Median` (`25–32d`). Khách hàng thực tế tái đặt hàng theo nhịp xấp xỉ **1 tháng**; đặt ngưỡng Lapsed mặc định `90` ngày sẽ bỏ lỡ toàn bộ cửa sổ can thiệp sớm.

**Recommendation:** Thay ngưỡng cứng 90 ngày bằng cảnh báo tự động 2 tầng:
- **Pre-Lapsed Trigger (`Ngày 62–70`, mốc P75):** Gửi email nhắc tái đặt hàng (*Replenishment Reminder*) kèm danh sách SKU đã mua gần nhất.
- **Formal Lapsed Threshold (`Ngày 78` all-orders / `88` cross-day, mốc P80):** Chuyển sang luồng Win-back có ưu đãi cá nhân hóa (ưu tiên khách có `F >= 3` hoặc `M >= £1,200`), đo lường bằng **30-day Reactivation Rate**.

---

### 2.3 Cohort Retention Matrix

![Monthly Cohort Retention Heatmap](../images/03_cohort_retention_heatmap.png)

**Key Finding:** Tỷ lệ giữ chân gãy mạnh nhất ngay tại bước **`M0 → M1`**, sau đó đi ngang ổn định quanh `20–25%` suốt cả năm và bật tăng theo mùa nhập hàng Q4. Điểm nghẽn cốt lõi nằm ở **chuyển đổi đơn hàng thứ 2** trong 30–60 ngày đầu, không phải giữ khách lâu năm.

**Supporting Evidence (Weighted Cohort Retention, loại ô rơi vào partial month `2011-12`):**
- `M0 = 100.00%` (`5,824` khách qua 24 cohort trọn vẹn) → **`M1 = 23.34%`** (`1,315 / 5,633`, giảm **`-76.66 pp`** ngay tháng đầu tiên).
- `M2 = 23.60%` | `M3 = 24.98%` | `M4–M10`: ổn định trong biên độ **`19.44%–22.81%`** | `M11 = 21.83%` → `M12 = 22.74%` (hiệu ứng mùa vụ Q4).
- Cohort `2009-12` có tỷ lệ cao bất thường (`M1 = 35%`, `M11 = 50%`, `M23 = 41%`) do **Left-Censoring** (gộp cả tệp khách B2B cũ đã mua từ trước khi bộ dữ liệu bắt đầu).

**Recommendation:** Triển khai chuỗi **Post-Purchase Onboarding** (Ngày 7: chăm sóc đơn đầu → Ngày 25 [đúng Median]: gợi ý tái đặt hàng kèm voucher đơn thứ 2 hiệu lực 14 ngày). **Mục tiêu:** tăng **M1 Retention thêm `+3–5 pp`** (`23.3% → 26–28%`) qua A/B test 50/50 theo cohort mới.

---

### 2.4 RFM Segmentation and Historical Revenue CLV

![RFM Pareto & Historical Revenue CLV](../images/06_rfm_pareto_clv.png)

| RFM Segment | Customers | % Customers | Total Orders | Total Revenue (GBP) | % Revenue | Historical CLV (GBP) | AOV (GBP) | Median R (d) | Median F |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Champions** | `1,258` | `21.50%` | `21,769` | `£11,581,397.40` | **`67.85%`** | **`£9,206.20`** | `£532.01` | `17` | `11` |
| **Loyal Customers** | `1,322` | `22.59%` | `7,425` | `£2,599,298.72` | `15.23%` | `£1,966.19` | `£350.07` | `66` | `4` |
| **Potential Loyalists** | `512` | `8.75%` | `785` | `£443,212.61` | `2.60%` | `£865.65` | **`£564.60`** | `26` | `2` |
| **At Risk** | `900` | `15.38%` | `4,214` | **`£1,837,804.72`** | **`10.77%`** | **`£2,042.01`** | `£436.12` | `334` | `4` |
| **Hibernating** | `1,860` | `31.78%` | `2,401` | `£606,869.27` | `3.56%` | `£326.27` | `£252.76` | `406` | `1` |
| **Total** | **`5,852`** | **`100.00%`** | **`36,594`** | **`£17,068,582.72`** | **`100.00%`** | **`£2,916.71`** | **`£466.43`** | **`96`** | **`3`** |

**Key Finding:**
- **Tập trung doanh thu cực độ:** `Champions` + `Loyal Customers` (`44.09%` khách) tạo **`83.08%` doanh thu (`£14.18M`)**.
- **Đòn bẩy ROI cao nhất nằm ở `At Risk` và `Potential Loyalists`:** `At Risk` sở hữu Historical CLV **`£2,042.01`** (cao hơn cả `Loyal Customers` `£1,966.19`) nhưng đã quá hạn mua lại ~4x ngưỡng Lapsed (`Med R = 334d`) → rủi ro thất thoát **`£1.84M`**. Trong khi đó `Potential Loyalists` đạt **AOV cao nhất toàn sàn (`£564.60`)**, cho thấy tín hiệu khách B2B/đơn lớn mới kích hoạt.
- **Lãng phí ngân sách nếu chạy dàn trải:** `Hibernating` chiếm gần `1/3` tập khách nhưng chỉ đóng góp `3.56%` doanh thu (`CLV £326.27`), không xứng đáng chi Paid Retargeting.

---

## 3. RFM Scoring Methodology and K-Means Validation

### 3.1 Outlier Governance and Frequency Ties Handling

![RFM Distributions & Outlier Audit](../images/04_rfm_distributions_outliers.png)

- **Outlier Governance:** `Frequency` (`Skew = 12.04`, max `373` đơn) và `Monetary` (`Skew = 25.33`, max `£580,987.04`) lệch phải mạnh do khách sỉ/B2B. **Giữ nguyên 100% khách VIP** trong tổng doanh thu, Rule-based RFM và Historical CLV; chỉ dùng `np.log1p` + `StandardScaler` riêng cho bước kiểm chứng K-Means.
- **Xử lý `ties` cho `Frequency`:** `1,618` khách (`27.65%`) chỉ mua `1` đơn nên `pd.qcut(..., q=5)` lỗi trùng biên; nếu dùng `rank(method='first')` sẽ đẩy ngẫu nhiên **`447` khách có `F = 1` sang `F_score = 2`**. Do đó mô hình dùng **Custom Business Bins** minh bạch cho `F` (`1`, `2`, `3–4`, `5–9`, `10+`), kết hợp `pd.qcut(5)` đảo chiều cho `R` (`R_score = 5`: `1–20d`; `R_score = 1`: `410–739d`) và thuận chiều cho `M`.

### 3.2 K-Means Validation Benchmark

![K-Means Elbow, Silhouette & Alignment Heatmap](../images/05_kmeans_elbow_silhouette.png)

- K-Means (`log1p + StandardScaler`) đạt điểm gãy **Elbow** (`Inertia = 4,882.0`) trùng đỉnh cục bộ **Silhouette = `0.3664` tại `k = 4`**, xác nhận độc lập 4 cụm hành vi khớp chặt với phân khúc Rule-based: **`83.9%`** `Champions` → *Active VIP*, **`95.5%`** `Hibernating` → *Dormant One-Timers*, **`93.0%`** `Potential Loyalists` → *Recent Emerging*, và **`79.6%`** `At Risk` → *Lapsed Mid-High Value*.
- **Quyết định vận hành:** Triển khai **Rule-based RFM (5 nhóm MECE)** cho CRM thay vì K-Means vì: (1) K-Means trộn lẫn *Potential* với *Loyal* và *At Risk* với *Loyal* đang nguội, làm mờ ranh giới Onboarding vs. Win-back; (2) tâm cụm K-Means dịch chuyển mỗi lần re-fit gây khó theo dõi *Segment Migration* theo tháng; (3) ngưỡng rule tường minh dễ tích hợp trực tiếp vào công cụ Marketing Automation.

---

## 4. CRM Action Plan and Budget Allocation

**Đề xuất phân bổ ngân sách CRM:** **50%** Retention & VIP (`Champions` + `Loyal Customers`) | **35%** High-Value Win-back (`At Risk`) | **15%** Repeat Activation (`Potential Loyalists`) | **~0%** Paid Ads (`Hibernating`).

| RFM Segment | Ưu tiên | Mục tiêu chiến lược | Hành động CRM cụ thể (Kênh & Ưu đãi) | KPI đo lường & Ngưỡng mục tiêu |
|---|---|---|---|---|
| **Champions** (`1,258`) | **P1 — Protect** | Duy trì tần suất & khai thác Referral *(không giảm giá sâu bào mòn biên)* | Account Manager cho top B2B, quyền đặt trước hàng mùa vụ Q4, quà tri ân & thưởng giới thiệu đối tác mới | 90d Retention `>= 85%`; Referral New Customers `>= 30`/quý |
| **At Risk** (`900`) | **P1 — Win-back** | Hồi sinh tệp khách CLV cao (`£2,042`) đang ngủ đông | Win-back 2 bước: Email cá nhân hóa theo SKU cũ + Telesales top 200 khách (`M > £2,500`), ưu đãi giới hạn 14 ngày | Win-back Rate `>= 10–15%` (`90–135` khách); Recovered Revenue `£180K–£275K` (A/B lift vs Control) |
| **Loyal Customers** (`1,322`) | **P2 — Grow** | Nâng AOV (`£350 → £385+`) & chặn trượt sang At Risk (`Med R = 66d` sát P75) | Cross-sell combo theo giỏ hàng lịch sử, nâng ngưỡng freeship, nhắc tái đặt hàng tự động trước mốc `62–70d` | AOV Lift `+8–10%`; Upgrade-to-Champion `>= 12%` trong 6 tháng |
| **Potential Loyalists** (`512`) | **P2 — Activate** | Khóa thói quen mua đơn thứ 3–4 (tận dụng AOV cao nhất `£565`) | Chuỗi Onboarding cá nhân hóa + voucher đơn kế tiếp kích hoạt trong cửa sổ `25–45d` (trước P75 `62d`) | 60d Repeat Conversion Lift `+5 pp` so với nhóm đối chứng |
| **Hibernating** (`1,860`) | **P3 — Suppress** | Kiểm soát tuyệt đối chi phí Marketing | Gửi **01 email tự động chi phí thấp**; loại khỏi toàn bộ **Paid Retargeting** nếu không tương tác sau 14 ngày | Paid Spend Saved; Cost per Reactivated `< 15%` AOV (`< £38`) |

---

## 5. Limitations and Next Steps

1. **Historical Revenue CLV (chưa phải Profit CLV):** Thiếu COGS và Marketing Spend/CAC nên chưa thể tính Net Profit CLV hoặc tỷ lệ LTV:CAC.
2. **Mất định danh khách hàng (`22.03%` sau deduplicate / `22.77%` raw):** `235,151` dòng thiếu `customer_id` (khách vãng lai / lỗi POS) phải loại khỏi Retention & RFM; cần phối hợp Engineering chuẩn hóa định danh tại checkout.
3. **Biên thời gian dữ liệu:** `2011-12` là partial month (dừng `09/12/2011`); `2009-12` chịu hiệu ứng left-censoring do là tháng đầu tiên của dataset.
4. **Lộ trình mở rộng:** Tích hợp COGS/CAC để chuyển sang *Profit CLV*, đồng thời bổ sung mô hình xác suất **BG/NBD + Gamma-Gamma** (dự báo số đơn & giá trị tương lai) và **Survival Analysis** cho xác suất rời bỏ theo thời gian.
