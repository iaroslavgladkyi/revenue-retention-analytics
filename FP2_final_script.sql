WITH
-- CTE 1: Base table (aggregation of payments by month)
monthly_revenue AS (
    SELECT
        date_trunc('month', payment_date)::date AS payment_month,
        user_id,
        SUM(revenue_amount_usd)                 AS total_revenue
    FROM project.games_payments
    GROUP BY 1, 2
),

-- CTE 2: Calendar months, Previous paid months, Next paid months
settlement_months AS (
    SELECT
        user_id,
        payment_month,
        total_revenue,
        date(payment_month - INTERVAL '1' month)    AS previous_calendar_month,
        date(payment_month + INTERVAL '1' month)    AS next_calendar_month,
        LAG(payment_month)  OVER (PARTITION BY user_id ORDER BY payment_month) AS previous_paid_month,
        LEAD(payment_month) OVER (PARTITION BY user_id ORDER BY payment_month) AS next_paid_month,
        LAG(total_revenue)  OVER (PARTITION BY user_id ORDER BY payment_month) AS previous_paid_month_revenue
    FROM monthly_revenue
),

-- CTE 3: Calculation of all metrics
metrics AS (
    SELECT
        user_id,
        payment_month,
        total_revenue,

    -- New MRR / New Paid Users
    CASE WHEN previous_paid_month IS NULL
         THEN total_revenue END                   AS new_mrr,
    CASE WHEN previous_paid_month IS NULL
         THEN 1 ELSE 0 END                          AS new_paid_users,

    -- Expansion Revenue
    CASE WHEN previous_paid_month = previous_calendar_month
          AND total_revenue > previous_paid_month_revenue
         THEN total_revenue - previous_paid_month_revenue
         ELSE 0 END                                 AS expansion_revenue,

    -- Contraction Revenue
    CASE WHEN previous_paid_month = previous_calendar_month
          AND total_revenue < previous_paid_month_revenue
         THEN total_revenue - previous_paid_month_revenue
         ELSE 0 END                                 AS contraction_revenue,

    -- Churned Users / Churned Revenue
    -- (if the next month of payment is not calendar-adjacent = collapsed)
    CASE WHEN next_paid_month IS NULL
          OR next_paid_month != next_calendar_month
         THEN 1 ELSE 0 END                          AS churned_users,

    CASE WHEN next_paid_month IS NULL
          OR next_paid_month != next_calendar_month
         THEN total_revenue ELSE 0 END            AS churned_revenue
    FROM settlement_months
)

-- Final SELECT: let's join the user info
SELECT
    m.user_id,
    m.payment_month,
    m.total_revenue,
    m.new_mrr,
    m.new_paid_users,
    m.expansion_revenue,
    m.contraction_revenue,
    m.churned_users,
    m.churned_revenue, 
    pu.language,
    pu.age,
    pu.has_older_device_model,
    pu.game_name
FROM metrics m
LEFT JOIN project.games_paid_users pu
    USING (user_id)
ORDER BY payment_month, user_id;