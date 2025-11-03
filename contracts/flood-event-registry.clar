(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u2000))
(define-constant ERR-INVALID-SEVERITY (err u2001))
(define-constant ERR-NOT-REPORTER (err u2002))

(define-data-var total-events uint u0)

(define-map reporters { who: principal } { active: bool })
(define-map latest-events { zone-id: uint } { severity: uint, water-level: uint, block: uint, reporter: principal })

(define-public (set-reporter (who principal) (active bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set reporters { who: who } { active: active })
    (ok true)
  )
)

(define-public (report-event (zone-id uint) (severity uint) (water-level uint))
  (let
    (
      (r (unwrap! (map-get? reporters { who: tx-sender }) ERR-NOT-REPORTER))
    )
    (asserts! (get active r) ERR-NOT-REPORTER)
    (asserts! (>= severity u1) ERR-INVALID-SEVERITY)
    (asserts! (<= severity u5) ERR-INVALID-SEVERITY)
    (map-set latest-events { zone-id: zone-id } { severity: severity, water-level: water-level, block: block-height, reporter: tx-sender })
    (var-set total-events (+ (var-get total-events) u1))
    (ok true)
  )
)

(define-read-only (get-latest-event (zone-id uint))
  (map-get? latest-events { zone-id: zone-id })
)

(define-read-only (get-reporter (who principal))
  (map-get? reporters { who: who })
)

(define-read-only (get-stats)
  { total-events: (var-get total-events) }
)
