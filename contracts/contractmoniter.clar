;; Contract Monitor
;; A system for monitoring contract health and performance metrics
;; Tracks contract activity, gas usage, and operational status

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-contract (err u101))
(define-constant err-invalid-amount (err u102))

;; Data structures for monitoring
(define-map contract-metrics 
  principal 
  {
    total-calls: uint,
    total-gas-used: uint,
    last-activity: uint,
    status: (string-ascii 20),
    performance-score: uint
  })

(define-map contract-alerts
  principal
  {
    alert-count: uint,
    last-alert: uint,
    alert-type: (string-ascii 50)
  })

;; Performance thresholds
(define-data-var gas-threshold uint u1000000) ;; Alert if gas usage exceeds this
(define-data-var inactivity-threshold uint u1000) ;; Alert if inactive for this many blocks

;; Function 1: Monitor Contract Performance
;; Records and analyzes contract performance metrics
(define-public (monitor-contract-performance (contract-address principal) (gas-used uint))
  (let (
    (current-metrics (default-to 
      {total-calls: u0, total-gas-used: u0, last-activity: u0, status: "unknown", performance-score: u100}
      (map-get? contract-metrics contract-address)))
    (new-total-calls (+ (get total-calls current-metrics) u1))
    (new-total-gas (+ (get total-gas-used current-metrics) gas-used))
    (current-block stacks-block-height)
    (avg-gas-per-call (/ new-total-gas new-total-calls))
    (performance-score (if (> avg-gas-per-call (var-get gas-threshold))
                         u50  ;; Poor performance
                         (if (< avg-gas-per-call (/ (var-get gas-threshold) u2))
                           u100 ;; Excellent performance
                           u75))) ;; Good performance
    (status (if (> avg-gas-per-call (var-get gas-threshold))
              "high-gas-usage"
              (if (> (- current-block (get last-activity current-metrics)) (var-get inactivity-threshold))
                "inactive"
                "healthy")))
  )
    (begin
      ;; Update contract metrics
      (map-set contract-metrics contract-address
        {
          total-calls: new-total-calls,
          total-gas-used: new-total-gas,
          last-activity: current-block,
          status: status,
          performance-score: performance-score
        })
      

      
      (ok {
        contract: contract-address,
        calls: new-total-calls,
        avg-gas: avg-gas-per-call,
        performance-score: performance-score,
        status: status
      })
    )
  ))

;; Function 2: Get Contract Health Report
;; Provides comprehensive health and performance analysis
(define-read-only (get-contract-health-report (contract-address principal))
  (let (
    (metrics (map-get? contract-metrics contract-address))
    (alerts (map-get? contract-alerts contract-address))
    (current-block stacks-block-height)
  )
    (match metrics
      contract-data
        (let (
          (blocks-since-activity (- current-block (get last-activity contract-data)))
          (avg-gas (if (> (get total-calls contract-data) u0)
                     (/ (get total-gas-used contract-data) (get total-calls contract-data))
                     u0))
          (health-status (get status contract-data))
          (is-active (< blocks-since-activity (var-get inactivity-threshold)))
        )
          (ok {
            contract-address: contract-address,
            total-calls: (get total-calls contract-data),
            total-gas-used: (get total-gas-used contract-data),
            average-gas-per-call: avg-gas,
            blocks-since-activity: blocks-since-activity,
            is-active: is-active,
            performance-score: (get performance-score contract-data),
            health-status: health-status,
            alert-info: (match alerts
                          alert-data (some {
                            alert-count: (get alert-count alert-data),
                            last-alert-block: (get last-alert alert-data),
                            last-alert-type: (get alert-type alert-data)
                          })
                          none),
            monitoring-recommendations: (if is-active
                                          (if (> avg-gas (var-get gas-threshold))
                                            "Consider optimizing gas usage"
                                            "Contract performing well")
                                          "Contract appears inactive - check functionality")
          }))
      (ok {
        contract-address: contract-address,
        total-calls: u0,
        total-gas-used: u0,
        average-gas-per-call: u0,
        blocks-since-activity: u0,
        is-active: false,
        performance-score: u0,
        health-status: "no-data",
        alert-info: none,
        monitoring-recommendations: "No monitoring data available for this contract"
      }))))

;; Helper function to trigger alerts
(define-private (trigger-alert (contract-address principal) (alert-type (string-ascii 50)))
  (let (
    (current-alerts (default-to {alert-count: u0, last-alert: u0, alert-type: "none"}
                                (map-get? contract-alerts contract-address)))
  )
    (map-set contract-alerts contract-address
      {
        alert-count: (+ (get alert-count current-alerts) u1),
        last-alert: stacks-block-height,
        alert-type: alert-type
      })
    (ok true)))

;; Admin functions
(define-public (update-gas-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set gas-threshold new-threshold)
    (ok true)))

(define-public (update-inactivity-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set inactivity-threshold new-threshold)
    (ok true)))

;; Read-only functions for thresholds
(define-read-only (get-gas-threshold)
  (ok (var-get gas-threshold)))
