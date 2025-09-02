(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-policy-expired (err u104))
(define-constant err-claim-already-filed (err u105))
(define-constant err-claim-not-approved (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-property-not-insured (err u108))

(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-claims-paid uint u0)

(define-map policies
    { policy-id: uint }
    {
        owner: principal,
        property-address: (string-ascii 100),
        coverage-amount: uint,
        premium-amount: uint,
        start-block: uint,
        end-block: uint,
        risk-level: uint,
        active: bool,
    }
)

(define-map claims
    { claim-id: uint }
    {
        policy-id: uint,
        claimant: principal,
        damage-amount: uint,
        description: (string-ascii 200),
        filed-at-block: uint,
        status: (string-ascii 20),
        approved-amount: uint,
    }
)

(define-map risk-zones
    { zone-id: uint }
    {
        zone-name: (string-ascii 50),
        base-premium-rate: uint,
        max-coverage: uint,
        active: bool,
    }
)

(define-map property-zones
    { property-address: (string-ascii 100) }
    { zone-id: uint }
)

(define-map user-policies
    {
        user: principal,
        policy-id: uint,
    }
    { exists: bool }
)

(define-map reward-points
    { user: principal }
    {
        total-points: uint,
        redeemed-points: uint,
        tier-level: uint,
        last-activity-block: uint,
        consecutive-claim-free-periods: uint,
    }
)

(define-map reward-tiers
    { tier-id: uint }
    {
        tier-name: (string-ascii 20),
        min-points: uint,
        discount-percentage: uint,
        bonus-multiplier: uint,
    }
)

(define-map point-redemptions
    { redemption-id: uint }
    {
        user: principal,
        points-used: uint,
        discount-amount: uint,
        redeemed-at-block: uint,
        policy-id: uint,
    }
)

(define-data-var next-redemption-id uint u1)

(define-public (initialize-zones)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set risk-zones { zone-id: u1 } {
            zone-name: "Low Risk",
            base-premium-rate: u100,
            max-coverage: u1000000,
            active: true,
        })
        (map-set risk-zones { zone-id: u2 } {
            zone-name: "Medium Risk",
            base-premium-rate: u200,
            max-coverage: u750000,
            active: true,
        })
        (map-set risk-zones { zone-id: u3 } {
            zone-name: "High Risk",
            base-premium-rate: u400,
            max-coverage: u500000,
            active: true,
        })
        (map-set risk-zones { zone-id: u4 } {
            zone-name: "Extreme Risk",
            base-premium-rate: u800,
            max-coverage: u250000,
            active: true,
        })
        (ok true)
    )
)

(define-public (initialize-reward-tiers)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set reward-tiers { tier-id: u1 } {
            tier-name: "Bronze",
            min-points: u0,
            discount-percentage: u5,
            bonus-multiplier: u1,
        })
        (map-set reward-tiers { tier-id: u2 } {
            tier-name: "Silver",
            min-points: u1000,
            discount-percentage: u10,
            bonus-multiplier: u2,
        })
        (map-set reward-tiers { tier-id: u3 } {
            tier-name: "Gold",
            min-points: u2500,
            discount-percentage: u15,
            bonus-multiplier: u3,
        })
        (map-set reward-tiers { tier-id: u4 } {
            tier-name: "Platinum",
            min-points: u5000,
            discount-percentage: u20,
            bonus-multiplier: u4,
        })
        (ok true)
    )
)

(define-public (set-property-zone
        (property-address (string-ascii 100))
        (zone-id uint)
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (map-get? risk-zones { zone-id: zone-id }))
            err-not-found
        )
        (map-set property-zones { property-address: property-address } { zone-id: zone-id })
        (ok true)
    )
)

(define-private (calculate-premium
        (coverage-amount uint)
        (zone-id uint)
        (duration-blocks uint)
    )
    (let (
            (zone-data (unwrap! (map-get? risk-zones { zone-id: zone-id }) u0))
            (base-rate (get base-premium-rate zone-data))
            (rate-per-block (/ base-rate u144))
        )
        (* (* coverage-amount rate-per-block) duration-blocks)
    )
)

(define-public (purchase-policy
        (property-address (string-ascii 100))
        (coverage-amount uint)
        (duration-blocks uint)
    )
    (let (
            (policy-id (var-get next-policy-id))
            (current-block stacks-block-height)
            (end-block (+ current-block duration-blocks))
            (property-zone-data (map-get? property-zones { property-address: property-address }))
        )
        (asserts! (> coverage-amount u0) err-invalid-amount)
        (asserts! (> duration-blocks u0) err-invalid-amount)
        (asserts! (is-some property-zone-data) err-not-found)

        (let (
                (zone-id (get zone-id (unwrap! property-zone-data err-not-found)))
                (zone-info (unwrap! (map-get? risk-zones { zone-id: zone-id }) err-not-found))
                (max-coverage (get max-coverage zone-info))
                (premium (calculate-premium coverage-amount zone-id duration-blocks))
            )
            (asserts! (<= coverage-amount max-coverage) err-invalid-amount)
            (asserts! (>= (stx-get-balance tx-sender) premium)
                err-insufficient-funds
            )

            (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))

            (map-set policies { policy-id: policy-id } {
                owner: tx-sender,
                property-address: property-address,
                coverage-amount: coverage-amount,
                premium-amount: premium,
                start-block: current-block,
                end-block: end-block,
                risk-level: zone-id,
                active: true,
            })

            (map-set user-policies {
                user: tx-sender,
                policy-id: policy-id,
            } { exists: true }
            )
            (var-set next-policy-id (+ policy-id u1))
            (var-set total-premiums-collected
                (+ (var-get total-premiums-collected) premium)
            )

            (begin
                (unwrap-panic (award-policy-points tx-sender duration-blocks premium))
                (ok policy-id)
            )
        )
    )
)

(define-public (file-claim
        (policy-id uint)
        (damage-amount uint)
        (description (string-ascii 200))
    )
    (let (
            (claim-id (var-get next-claim-id))
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq (get owner policy-data) tx-sender) err-owner-only)
        (asserts! (get active policy-data) err-policy-expired)
        (asserts! (<= current-block (get end-block policy-data))
            err-policy-expired
        )
        (asserts! (> damage-amount u0) err-invalid-amount)
        (asserts! (is-none (map-get? claims { claim-id: claim-id }))
            err-already-exists
        )

        (map-set claims { claim-id: claim-id } {
            policy-id: policy-id,
            claimant: tx-sender,
            damage-amount: damage-amount,
            description: description,
            filed-at-block: current-block,
            status: "pending",
            approved-amount: u0,
        })

        (var-set next-claim-id (+ claim-id u1))
        (ok claim-id)
    )
)

(define-public (approve-claim
        (claim-id uint)
        (approved-amount uint)
    )
    (let (
            (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found))
            (policy-id (get policy-id claim-data))
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
            (coverage-amount (get coverage-amount policy-data))
            (claimant (get claimant claim-data))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-eq (get status claim-data) "pending")
            err-claim-already-filed
        )
        (asserts! (<= approved-amount coverage-amount) err-invalid-amount)
        (asserts! (>= (stx-get-balance (as-contract tx-sender)) approved-amount)
            err-insufficient-funds
        )

        (if (> approved-amount u0)
            (try! (as-contract (stx-transfer? approved-amount tx-sender claimant)))
            true
        )

        (map-set claims { claim-id: claim-id }
            (merge claim-data {
                status: "approved",
                approved-amount: approved-amount,
            })
        )

        (var-set total-claims-paid
            (+ (var-get total-claims-paid) approved-amount)
        )
        (ok true)
    )
)

(define-public (deny-claim (claim-id uint))
    (let ((claim-data (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-eq (get status claim-data) "pending")
            err-claim-already-filed
        )

        (map-set claims { claim-id: claim-id }
            (merge claim-data { status: "denied" })
        )

        (ok true)
    )
)

(define-public (cancel-policy (policy-id uint))
    (let (
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
            (current-block stacks-block-height)
            (remaining-blocks (- (get end-block policy-data) current-block))
            (total-blocks (- (get end-block policy-data) (get start-block policy-data)))
            (premium-paid (get premium-amount policy-data))
        )
        (asserts! (is-eq (get owner policy-data) tx-sender) err-owner-only)
        (asserts! (get active policy-data) err-policy-expired)
        (asserts! (> remaining-blocks u0) err-policy-expired)

        (let ((refund-amount (/ (* premium-paid remaining-blocks) total-blocks)))
            (if (> refund-amount u0)
                (try! (as-contract (stx-transfer? refund-amount tx-sender (get owner policy-data))))
                true
            )

            (map-set policies { policy-id: policy-id }
                (merge policy-data { active: false })
            )

            (ok refund-amount)
        )
    )
)

(define-public (extend-policy
        (policy-id uint)
        (additional-blocks uint)
    )
    (let (
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
            (coverage-amount (get coverage-amount policy-data))
            (zone-id (get risk-level policy-data))
            (additional-premium (calculate-premium coverage-amount zone-id additional-blocks))
        )
        (asserts! (is-eq (get owner policy-data) tx-sender) err-owner-only)
        (asserts! (get active policy-data) err-policy-expired)
        (asserts! (>= (stx-get-balance tx-sender) additional-premium)
            err-insufficient-funds
        )

        (try! (stx-transfer? additional-premium tx-sender (as-contract tx-sender)))

        (map-set policies { policy-id: policy-id }
            (merge policy-data {
                end-block: (+ (get end-block policy-data) additional-blocks),
                premium-amount: (+ (get premium-amount policy-data) additional-premium),
            })
        )

        (var-set total-premiums-collected
            (+ (var-get total-premiums-collected) additional-premium)
        )
        (ok true)
    )
)

(define-public (update-risk-zone
        (zone-id uint)
        (zone-name (string-ascii 50))
        (base-premium-rate uint)
        (max-coverage uint)
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (map-get? risk-zones { zone-id: zone-id }))
            err-not-found
        )

        (map-set risk-zones { zone-id: zone-id } {
            zone-name: zone-name,
            base-premium-rate: base-premium-rate,
            max-coverage: max-coverage,
            active: true,
        })
        (ok true)
    )
)

(define-public (withdraw-funds
        (amount uint)
        (recipient principal)
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= (stx-get-balance (as-contract tx-sender)) amount)
            err-insufficient-funds
        )
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (ok true)
    )
)

(define-read-only (get-policy (policy-id uint))
    (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-claim (claim-id uint))
    (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-risk-zone (zone-id uint))
    (map-get? risk-zones { zone-id: zone-id })
)

(define-read-only (get-property-zone (property-address (string-ascii 100)))
    (map-get? property-zones { property-address: property-address })
)

(define-read-only (get-premium-quote
        (property-address (string-ascii 100))
        (coverage-amount uint)
        (duration-blocks uint)
    )
    (match (map-get? property-zones { property-address: property-address })
        zone-data (ok (calculate-premium coverage-amount (get zone-id zone-data)
            duration-blocks
        ))
        err-not-found
    )
)

(define-read-only (is-policy-active (policy-id uint))
    (match (map-get? policies { policy-id: policy-id })
        policy-data (and
            (get active policy-data)
            (<= stacks-block-height (get end-block policy-data))
        )
        false
    )
)

(define-read-only (get-user-active-policies (user principal))
    (let (
            (policy-1 (map-get? user-policies {
                user: user,
                policy-id: u1,
            }))
            (policy-2 (map-get? user-policies {
                user: user,
                policy-id: u2,
            }))
            (policy-3 (map-get? user-policies {
                user: user,
                policy-id: u3,
            }))
            (policy-4 (map-get? user-policies {
                user: user,
                policy-id: u4,
            }))
            (policy-5 (map-get? user-policies {
                user: user,
                policy-id: u5,
            }))
        )
        (filter is-policy-valid
            (list
                (if (is-some policy-1)
                    (some u1)
                    none
                )
                (if (is-some policy-2)
                    (some u2)
                    none
                )
                (if (is-some policy-3)
                    (some u3)
                    none
                )
                (if (is-some policy-4)
                    (some u4)
                    none
                )
                (if (is-some policy-5)
                    (some u5)
                    none
                )
            ))
    )
)

(define-private (is-policy-valid (policy-id-opt (optional uint)))
    (match policy-id-opt
        policy-id (is-policy-active policy-id)
        false
    )
)

(define-read-only (get-contract-balance)
    (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-contract-stats)
    {
        total-premiums: (var-get total-premiums-collected),
        total-claims: (var-get total-claims-paid),
        contract-balance: (get-contract-balance),
        next-policy-id: (var-get next-policy-id),
        next-claim-id: (var-get next-claim-id),
    }
)

(define-read-only (can-file-claim (policy-id uint))
    (match (map-get? policies { policy-id: policy-id })
        policy-data (and
            (get active policy-data)
            (<= stacks-block-height (get end-block policy-data))
            (is-eq (get owner policy-data) tx-sender)
        )
        false
    )
)

(define-public (batch-approve-claims
        (claim-ids (list 10 uint))
        (approved-amounts (list 10 uint))
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-eq (len claim-ids) (len approved-amounts))
            err-invalid-amount
        )
        (fold process-claim-approval
            (map make-claim-approval-pair claim-ids approved-amounts)
            (ok true)
        )
    )
)

(define-private (make-claim-approval-pair
        (claim-id uint)
        (amount uint)
    )
    {
        claim-id: claim-id,
        amount: amount,
    }
)

(define-private (process-claim-approval
        (approval-data {
            claim-id: uint,
            amount: uint,
        })
        (previous-result (response bool uint))
    )
    (match previous-result
        success (approve-claim (get claim-id approval-data) (get amount approval-data))
        error (err error)
    )
)

(define-read-only (get-zone-statistics (zone-id uint))
    (match (map-get? risk-zones { zone-id: zone-id })
        zone-data (ok {
            zone-info: zone-data,
            policies-count: (get count
                (fold count-zone-policies (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) {
                    zone: zone-id,
                    count: u0,
                })
            ),
        })
        err-not-found
    )
)

(define-private (count-zone-policies
        (policy-id uint)
        (acc {
            zone: uint,
            count: uint,
        })
    )
    (match (map-get? policies { policy-id: policy-id })
        policy-data (if (is-eq (get risk-level policy-data) (get zone acc))
            {
                zone: (get zone acc),
                count: (+ (get count acc) u1),
            }
            acc
        )
        acc
    )
)

(define-read-only (get-claims-by-status (status (string-ascii 20)))
    (fold check-claim-status (list u1 u2 u3 u4 u5) {
        target-status: status,
        matching-claims: (list),
    })
)

(define-private (check-claim-status
        (claim-id uint)
        (acc {
            target-status: (string-ascii 20),
            matching-claims: (list 5 uint),
        })
    )
    (match (map-get? claims { claim-id: claim-id })
        claim-data (if (is-eq (get status claim-data) (get target-status acc))
            {
                target-status: (get target-status acc),
                matching-claims: (unwrap!
                    (as-max-len? (append (get matching-claims acc) claim-id) u5)
                    acc
                ),
            }
            acc
        )
        acc
    )
)

(define-public (emergency-pause-all-policies)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (fold pause-policy (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) (ok true))
    )
)

(define-private (pause-policy
        (policy-id uint)
        (previous-result (response bool uint))
    )
    (match previous-result
        success (match (map-get? policies { policy-id: policy-id })
            policy-data (begin
                (map-set policies { policy-id: policy-id }
                    (merge policy-data { active: false })
                )
                (ok true)
            )
            (ok true)
        )
        error (err error)
    )
)

(define-read-only (get-policy-expiry-status (policy-id uint))
    (match (map-get? policies { policy-id: policy-id })
        policy-data (let (
                (current-block stacks-block-height)
                (end-block (get end-block policy-data))
                (blocks-remaining (if (> end-block current-block)
                    (- end-block current-block)
                    u0
                ))
            )
            (some {
                policy-id: policy-id,
                active: (get active policy-data),
                expired: (> current-block end-block),
                blocks-remaining: blocks-remaining,
                expires-at-block: end-block,
            })
        )
        none
    )
)

(define-private (award-policy-points
        (user principal)
        (duration-blocks uint)
        (premium uint)
    )
    (let (
            (current-rewards (default-to {
                total-points: u0,
                redeemed-points: u0,
                tier-level: u1,
                last-activity-block: u0,
                consecutive-claim-free-periods: u0,
            }
                (map-get? reward-points { user: user })
            ))
            (base-points (/ duration-blocks u144))
            (premium-bonus (/ premium u100000))
            (tier-multiplier (get bonus-multiplier
                (default-to {
                    tier-name: "Bronze",
                    min-points: u0,
                    discount-percentage: u5,
                    bonus-multiplier: u1,
                }
                    (map-get? reward-tiers { tier-id: (get tier-level current-rewards) })
                )))
            (total-new-points (* (+ base-points premium-bonus) tier-multiplier))
            (updated-total (+ (get total-points current-rewards) total-new-points))
            (new-tier (calculate-user-tier updated-total))
        )
        (map-set reward-points { user: user } {
            total-points: updated-total,
            redeemed-points: (get redeemed-points current-rewards),
            tier-level: new-tier,
            last-activity-block: stacks-block-height,
            consecutive-claim-free-periods: (get consecutive-claim-free-periods current-rewards),
        })
        (ok total-new-points)
    )
)

(define-private (calculate-user-tier (total-points uint))
    (if (>= total-points u5000)
        u4
        (if (>= total-points u2500)
            u3
            (if (>= total-points u1000)
                u2
                u1
            )
        )
    )
)

(define-public (redeem-points-for-discount
        (points-to-redeem uint)
        (policy-id uint)
    )
    (let (
            (user-rewards (unwrap! (map-get? reward-points { user: tx-sender }) err-not-found))
            (available-points (- (get total-points user-rewards) (get redeemed-points user-rewards)))
            (tier-info (unwrap!
                (map-get? reward-tiers { tier-id: (get tier-level user-rewards) })
                err-not-found
            ))
            (discount-percentage (get discount-percentage tier-info))
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
            (premium-amount (get premium-amount policy-data))
            (redemption-id (var-get next-redemption-id))
        )
        (asserts! (is-eq (get owner policy-data) tx-sender) err-owner-only)
        (asserts! (>= available-points points-to-redeem) err-insufficient-funds)
        (asserts! (> points-to-redeem u0) err-invalid-amount)

        (let (
                (discount-amount (/ (* premium-amount discount-percentage points-to-redeem) u10000))
                (max-discount (/ premium-amount u2))
                (final-discount (if (> discount-amount max-discount)
                    max-discount
                    discount-amount
                ))
            )
            (asserts!
                (>= (stx-get-balance (as-contract tx-sender)) final-discount)
                err-insufficient-funds
            )

            (try! (as-contract (stx-transfer? final-discount tx-sender tx-sender)))

            (map-set reward-points { user: tx-sender }
                (merge user-rewards { redeemed-points: (+ (get redeemed-points user-rewards) points-to-redeem) })
            )

            (map-set point-redemptions { redemption-id: redemption-id } {
                user: tx-sender,
                points-used: points-to-redeem,
                discount-amount: final-discount,
                redeemed-at-block: stacks-block-height,
                policy-id: policy-id,
            })

            (var-set next-redemption-id (+ redemption-id u1))
            (ok final-discount)
        )
    )
)

(define-public (update-claim-free-streak (user principal))
    (let (
            (current-rewards (unwrap! (map-get? reward-points { user: user }) err-not-found))
            (new-streak (+ (get consecutive-claim-free-periods current-rewards) u1))
            (bonus-points (if (> new-streak u4)
                (* new-streak u50)
                u0
            ))
            (updated-total (+ (get total-points current-rewards) bonus-points))
            (new-tier (calculate-user-tier updated-total))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        (map-set reward-points { user: user } {
            total-points: updated-total,
            redeemed-points: (get redeemed-points current-rewards),
            tier-level: new-tier,
            last-activity-block: stacks-block-height,
            consecutive-claim-free-periods: new-streak,
        })
        (ok new-streak)
    )
)

(define-read-only (get-user-rewards (user principal))
    (match (map-get? reward-points { user: user })
        rewards-data (let (
                (tier-info (default-to {
                    tier-name: "Bronze",
                    min-points: u0,
                    discount-percentage: u5,
                    bonus-multiplier: u1,
                }
                    (map-get? reward-tiers { tier-id: (get tier-level rewards-data) })
                ))
                (available-points (- (get total-points rewards-data)
                    (get redeemed-points rewards-data)
                ))
            )
            (ok {
                total-points: (get total-points rewards-data),
                available-points: available-points,
                redeemed-points: (get redeemed-points rewards-data),
                tier-level: (get tier-level rewards-data),
                tier-name: (get tier-name tier-info),
                discount-percentage: (get discount-percentage tier-info),
                consecutive-claim-free-periods: (get consecutive-claim-free-periods rewards-data),
                last-activity-block: (get last-activity-block rewards-data),
            })
        )
        err-not-found
    )
)

(define-read-only (get-reward-tier (tier-id uint))
    (map-get? reward-tiers { tier-id: tier-id })
)

(define-read-only (get-redemption-history (user principal))
    (let (
            (redemption-1 (map-get? point-redemptions { redemption-id: u1 }))
            (redemption-2 (map-get? point-redemptions { redemption-id: u2 }))
            (redemption-3 (map-get? point-redemptions { redemption-id: u3 }))
            (redemption-4 (map-get? point-redemptions { redemption-id: u4 }))
            (redemption-5 (map-get? point-redemptions { redemption-id: u5 }))
        )
        (fold filter-user-redemptions
            (list redemption-1 redemption-2 redemption-3 redemption-4
                redemption-5) {
            target-user: user,
            matching-redemptions: (list),
        })
    )
)

(define-private (filter-user-redemptions
        (redemption-opt (optional {
            user: principal,
            points-used: uint,
            discount-amount: uint,
            redeemed-at-block: uint,
            policy-id: uint,
        }))
        (acc {
            target-user: principal,
            matching-redemptions: (list 5
                {
                user: principal,
                points-used: uint,
                discount-amount: uint,
                redeemed-at-block: uint,
                policy-id: uint,
            }),
        })
    )
    (match redemption-opt
        redemption-data (if (is-eq (get user redemption-data) (get target-user acc))
            {
                target-user: (get target-user acc),
                matching-redemptions: (unwrap!
                    (as-max-len?
                        (append (get matching-redemptions acc) redemption-data)
                        u5
                    )
                    acc
                ),
            }
            acc
        )
        acc
    )
)
