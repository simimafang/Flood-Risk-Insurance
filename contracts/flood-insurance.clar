;; Flood Risk Insurance Smart Contract
;; A comprehensive insurance contract for flood risk management

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u1000))
(define-constant ERR-POLICY-NOT-FOUND (err u1001))
(define-constant ERR-POLICY-EXPIRED (err u1002))
(define-constant ERR-INVALID-PREMIUM (err u1003))
(define-constant ERR-INSUFFICIENT-COVERAGE (err u1004))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u1005))
(define-constant ERR-INVALID-RISK-LEVEL (err u1006))
(define-constant ERR-POLICY-ALREADY-ACTIVE (err u1007))
(define-constant ERR-CLAIM-EXCEEDS-COVERAGE (err u1008))

;; Data Variables
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-policies uint u0)
(define-data-var total-claims-paid uint u0)

;; Data Maps
(define-map policies
    { policy-id: uint }
    {
        owner: principal,
        property-value: uint,
        coverage-amount: uint,
        premium: uint,
        risk-level: uint, ;; 1-5 scale (1=low, 5=extreme)
        start-block: uint,
        duration-blocks: uint,
        is-active: bool,
    }
)

(define-map claims
    { claim-id: uint }
    {
        policy-id: uint,
        claimant: principal,
        damage-amount: uint,
        claim-block: uint,
        is-processed: bool,
        is-approved: bool,
        payout-amount: uint,
    }
)

(define-map user-policies
    { user: principal }
    { policy-ids: (list 50 uint) }
)

(define-map risk-zones
    { zone-id: uint }
    {
        base-risk: uint,
        flood-history: uint,
        elevation-factor: uint,
        drainage-quality: uint,
    }
)

;; Public Functions

;; Create new insurance policy
(define-public (create-policy
        (property-value uint)
        (coverage-amount uint)
        (zone-id uint)
        (duration-blocks uint)
    )
    (let (
            (policy-id (var-get next-policy-id))
            (risk-level (calculate-risk-level zone-id property-value))
            (premium (calculate-premium coverage-amount risk-level duration-blocks))
            (current-policies (default-to { policy-ids: (list) }
                (map-get? user-policies { user: tx-sender })
            ))
        )
        (asserts! (> coverage-amount u0) ERR-INVALID-PREMIUM)
        (asserts! (<= coverage-amount property-value) ERR-INSUFFICIENT-COVERAGE)
        (asserts! (>= risk-level u1) ERR-INVALID-RISK-LEVEL)
        (asserts! (<= risk-level u5) ERR-INVALID-RISK-LEVEL)

        (try! (stx-transfer? premium tx-sender CONTRACT-OWNER))

        (map-set policies { policy-id: policy-id } {
            owner: tx-sender,
            property-value: property-value,
            coverage-amount: coverage-amount,
            premium: premium,
            risk-level: risk-level,
            start-block: block-height,
            duration-blocks: duration-blocks,
            is-active: true,
        })

        (map-set user-policies { user: tx-sender } { policy-ids: (unwrap!
            (as-max-len? (append (get policy-ids current-policies) policy-id) u50)
            ERR-POLICY-ALREADY-ACTIVE
        ) }
        )

        (var-set next-policy-id (+ policy-id u1))
        (var-set total-policies (+ (var-get total-policies) u1))

        (ok policy-id)
    )
)

;; File flood damage claim
(define-public (file-claim
        (policy-id uint)
        (damage-amount uint)
    )
    (let (
            (policy (unwrap! (map-get? policies { policy-id: policy-id })
                ERR-POLICY-NOT-FOUND
            ))
            (claim-id (var-get next-claim-id))
        )
        (asserts! (is-eq (get owner policy) tx-sender) ERR-UNAUTHORIZED)
        (asserts! (get is-active policy) ERR-POLICY-EXPIRED)
        (asserts!
            (>= (+ (get start-block policy) (get duration-blocks policy))
                block-height
            )
            ERR-POLICY-EXPIRED
        )
        (asserts! (> damage-amount u0) ERR-INVALID-PREMIUM)

        (map-set claims { claim-id: claim-id } {
            policy-id: policy-id,
            claimant: tx-sender,
            damage-amount: damage-amount,
            claim-block: block-height,
            is-processed: false,
            is-approved: false,
            payout-amount: u0,
        })

        (var-set next-claim-id (+ claim-id u1))
        (ok claim-id)
    )
)

;; Process claim (only contract owner)
(define-public (process-claim
        (claim-id uint)
        (approved bool)
    )
    (let (
            (claim (unwrap! (map-get? claims { claim-id: claim-id })
                ERR-POLICY-NOT-FOUND
            ))
            (policy (unwrap! (map-get? policies { policy-id: (get policy-id claim) })
                ERR-POLICY-NOT-FOUND
            ))
            (payout-amount (if approved
                (min (get damage-amount claim) (get coverage-amount policy))
                u0
            ))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (asserts! (not (get is-processed claim)) ERR-CLAIM-ALREADY-PROCESSED)

        (map-set claims { claim-id: claim-id }
            (merge claim {
                is-processed: true,
                is-approved: approved,
                payout-amount: payout-amount,
            })
        )

        (if (and approved (> payout-amount u0))
            (begin
                (try! (stx-transfer? payout-amount CONTRACT-OWNER (get claimant claim)))
                (var-set total-claims-paid
                    (+ (var-get total-claims-paid) payout-amount)
                )
                (ok payout-amount)
            )
            (ok u0)
        )
    )
)

;; Set risk zone data (only contract owner)
(define-public (set-risk-zone
        (zone-id uint)
        (base-risk uint)
        (flood-history uint)
        (elevation-factor uint)
        (drainage-quality uint)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (asserts! (>= base-risk u1) ERR-INVALID-RISK-LEVEL)
        (asserts! (<= base-risk u5) ERR-INVALID-RISK-LEVEL)

        (map-set risk-zones { zone-id: zone-id } {
            base-risk: base-risk,
            flood-history: flood-history,
            elevation-factor: elevation-factor,
            drainage-quality: drainage-quality,
        })
        (ok true)
    )
)

;; Cancel policy (only policy owner)
(define-public (cancel-policy (policy-id uint))
    (let ((policy (unwrap! (map-get? policies { policy-id: policy-id })
            ERR-POLICY-NOT-FOUND
        )))
        (asserts! (is-eq (get owner policy) tx-sender) ERR-UNAUTHORIZED)
        (asserts! (get is-active policy) ERR-POLICY-EXPIRED)

        (map-set policies { policy-id: policy-id }
            (merge policy { is-active: false })
        )
        (ok true)
    )
)

;; Read-only Functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
    (map-get? policies { policy-id: policy-id })
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
    (map-get? claims { claim-id: claim-id })
)

;; Get user policies
(define-read-only (get-user-policies (user principal))
    (map-get? user-policies { user: user })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-policies: (var-get total-policies),
        total-claims-paid: (var-get total-claims-paid),
        next-policy-id: (var-get next-policy-id),
        next-claim-id: (var-get next-claim-id),
    }
)

;; Calculate premium based on coverage, risk level, and duration
(define-read-only (calculate-premium
        (coverage-amount uint)
        (risk-level uint)
        (duration-blocks uint)
    )
    (let (
            (base-rate u10) ;; 0.1% base rate
            (risk-multiplier (+ u100 (* risk-level u50))) ;; 100% + (risk-level * 50%)
            (duration-factor (/ duration-blocks u4380)) ;; Approximate blocks per month
            (premium-calculation (/ (* (* coverage-amount base-rate) risk-multiplier) u10000))
        )
        (max u1000 (* (/ premium-calculation u1000) duration-factor))
        ;; Minimum premium of 1000 microSTX
    )
)

;; Calculate risk level for a zone and property value
(define-read-only (calculate-risk-level
        (zone-id uint)
        (property-value uint)
    )
    (match (map-get? risk-zones { zone-id: zone-id })
        zone-data
        (let (
                (base-risk (get base-risk zone-data))
                (flood-history (get flood-history zone-data))
                (elevation-factor (get elevation-factor zone-data))
                (drainage-quality (get drainage-quality zone-data))
                (value-factor (if (> property-value u1000000)
                    u1
                    u0
                ))
                ;; High-value property factor
                (calculated-risk (+ base-risk
                    (/
                        (+ flood-history (- u5 elevation-factor)
                            (- u5 drainage-quality) value-factor
                        )
                        u4
                    )))
            )
            (min u5 (max u1 calculated-risk))
        )
        u3 ;; Default medium risk if zone not found
    )
)

;; Get risk zone data
(define-read-only (get-risk-zone (zone-id uint))
    (map-get? risk-zones { zone-id: zone-id })
)

;; Check if policy is active
(define-read-only (is-policy-active (policy-id uint))
    (match (map-get? policies { policy-id: policy-id })
        policy (and
            (get is-active policy)
            (>= (+ (get start-block policy) (get duration-blocks policy))
                block-height
            )
        )
        false
    )
)

;; Private Functions

;; Helper function to get minimum of two uints
(define-private (min
        (a uint)
        (b uint)
    )
    (if (<= a b)
        a
        b
    )
)

;; Helper function to get maximum of two uints
(define-private (max
        (a uint)
        (b uint)
    )
    (if (>= a b)
        a
        b
    )
)
