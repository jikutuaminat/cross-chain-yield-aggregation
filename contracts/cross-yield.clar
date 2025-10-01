;; Cross-Chain Yield Aggregation Smart Contract
;; Automatically optimizes yields across multiple blockchain networks

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-user (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-protocol-not-found (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-bridge-failed (err u106))
(define-constant err-invalid-chain (err u107))
(define-constant err-yield-too-low (err u108))
(define-constant err-strategy-not-found (err u109))
(define-constant err-risk-too-high (err u110))

;; Data Variables
(define-data-var next-user-id uint u1)
(define-data-var next-protocol-id uint u1)
(define-data-var next-strategy-id uint u1)
(define-data-var total-assets-managed uint u0)
(define-data-var total-yield-generated uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5%
(define-data-var min-yield-threshold uint u500) ;; 5%
(define-data-var max-risk-score uint u70) ;; Maximum risk score of 70/100

;; Data Maps
(define-map yield-farmers 
    uint 
    {
        owner: principal,
        total-deposited: uint,
        total-earned: uint,
        active-strategies: (list 10 uint),
        risk-tolerance: uint,
        auto-compound: bool,
        last-rebalance: uint,
        joined-at: uint
    }
)

(define-map blockchain-protocols 
    uint 
    {
        chain-name: (string-ascii 50),
        protocol-name: (string-ascii 100),
        current-apy: uint,
        tvl: uint,
        risk-score: uint,
        bridge-fee: uint,
        gas-cost: uint,
        last-updated: uint,
        active: bool
    }
)

(define-map yield-strategies 
    uint 
    {
        user-id: uint,
        protocol-id: uint,
        allocated-amount: uint,
        target-yield: uint,
        current-yield: uint,
        bridge-transactions: uint,
        total-fees-paid: uint,
        profit-generated: uint,
        created-at: uint,
        last-rebalanced: uint,
        active: bool
    }
)

(define-map cross-chain-bridges 
    uint 
    {
        from-chain: (string-ascii 50),
        to-chain: (string-ascii 50),
        bridge-name: (string-ascii 100),
        fee-rate: uint,
        security-score: uint,
        processing-time: uint,
        daily-volume: uint,
        active: bool
    }
)

(define-map user-balances 
    uint 
    uint
)

(define-map protocol-performance 
    uint 
    {
        total-users: uint,
        total-deposited: uint,
        average-apy: uint,
        success-rate: uint,
        last-performance-check: uint
    }
)

(define-map risk-assessments 
    { protocol-id: uint, network-id: uint }
    {
        smart-contract-risk: uint,
        bridge-risk: uint,
        liquidity-risk: uint,
        regulatory-risk: uint,
        overall-score: uint,
        assessment-date: uint
    }
)

;; Private Functions
(define-private (is-valid-user (user-id uint))
    (is-some (map-get? yield-farmers user-id))
)

(define-private (calculate-after-fee-yield (gross-yield uint) (bridge-fee uint) (gas-cost uint))
    (let 
        (
            (total-fees (+ bridge-fee gas-cost))
            (platform-fee (* gross-yield (var-get platform-fee-rate) (/ u1 u10000)))
            (net-yield (- gross-yield (+ total-fees platform-fee)))
        )
        (if (> net-yield u0) net-yield u0)
    )
)

(define-private (assess-bridge-risk (from-chain (string-ascii 50)) (to-chain (string-ascii 50)))
    (let 
        (
            (base-risk u30) ;; Base risk score
            (chain-compatibility-bonus u10)
        )
        (- base-risk chain-compatibility-bonus)
    )
)

(define-private (should-rebalance (strategy-id uint))
    (match (map-get? yield-strategies strategy-id)
        strategy 
        (let 
            (
                (current-yield (get current-yield strategy))
                (target-yield (get target-yield strategy))
                (yield-difference (if (> current-yield target-yield) 
                                    (- current-yield target-yield)
                                    (- target-yield current-yield)))
            )
            (> yield-difference (var-get min-yield-threshold))
        )
        false
    )
)

(define-private (update-user-stats (user-id uint) (profit uint))
    (match (map-get? yield-farmers user-id)
        farmer 
        (begin
            (map-set yield-farmers user-id 
                (merge farmer {
                    total-earned: (+ (get total-earned farmer) profit),
                    last-rebalance: block-height
                })
            )
            true
        )
        false
    )
)

;; Public Functions

;; User Registration
(define-public (register-yield-farmer (risk-tolerance uint) (auto-compound bool))
    (let 
        (
            (user-id (var-get next-user-id))
        )
        (asserts! (<= risk-tolerance u100) err-invalid-amount)
        (map-set yield-farmers user-id {
            owner: tx-sender,
            total-deposited: u0,
            total-earned: u0,
            active-strategies: (list),
            risk-tolerance: risk-tolerance,
            auto-compound: auto-compound,
            last-rebalance: block-height,
            joined-at: block-height
        })
        (map-set user-balances user-id u0)
        (var-set next-user-id (+ user-id u1))
        (ok user-id)
    )
)

;; Protocol Registration
(define-public (register-protocol 
    (chain-name (string-ascii 50)) 
    (protocol-name (string-ascii 100)) 
    (current-apy uint) 
    (tvl uint) 
    (risk-score uint)
    (bridge-fee uint)
    (gas-cost uint))
    (let 
        (
            (protocol-id (var-get next-protocol-id))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= risk-score u100) err-invalid-amount)
        (asserts! (> current-apy u0) err-invalid-amount)
        
        (map-set blockchain-protocols protocol-id {
            chain-name: chain-name,
            protocol-name: protocol-name,
            current-apy: current-apy,
            tvl: tvl,
            risk-score: risk-score,
            bridge-fee: bridge-fee,
            gas-cost: gas-cost,
            last-updated: block-height,
            active: true
        })
        
        (map-set protocol-performance protocol-id {
            total-users: u0,
            total-deposited: u0,
            average-apy: current-apy,
            success-rate: u100,
            last-performance-check: block-height
        })
        
        (var-set next-protocol-id (+ protocol-id u1))
        (ok protocol-id)
    )
)

;; Deposit Assets for Yield Optimization
(define-public (deposit-assets (user-id uint) (amount uint))
    (let 
        (
            (current-balance (default-to u0 (map-get? user-balances user-id)))
        )
        (asserts! (is-valid-user user-id) err-invalid-user)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (is-eq tx-sender (get owner (unwrap! (map-get? yield-farmers user-id) err-invalid-user))) err-unauthorized)
        
        ;; Update user balance
        (map-set user-balances user-id (+ current-balance amount))
        
        ;; Update user stats
        (match (map-get? yield-farmers user-id)
            farmer 
            (map-set yield-farmers user-id 
                (merge farmer {
                    total-deposited: (+ (get total-deposited farmer) amount)
                })
            )
            false
        )
        
        ;; Update global stats
        (var-set total-assets-managed (+ (var-get total-assets-managed) amount))
        (ok amount)
    )
)

;; Create Yield Strategy
(define-public (create-yield-strategy 
    (user-id uint) 
    (protocol-id uint) 
    (allocated-amount uint)
    (target-yield uint))
    (let 
        (
            (strategy-id (var-get next-strategy-id))
            (user-balance (default-to u0 (map-get? user-balances user-id)))
        )
        (asserts! (is-valid-user user-id) err-invalid-user)
        (asserts! (is-some (map-get? blockchain-protocols protocol-id)) err-protocol-not-found)
        (asserts! (>= user-balance allocated-amount) err-insufficient-balance)
        (asserts! (> allocated-amount u0) err-invalid-amount)
        (asserts! (is-eq tx-sender (get owner (unwrap! (map-get? yield-farmers user-id) err-invalid-user))) err-unauthorized)
        
        ;; Check protocol risk against user tolerance
        (match (map-get? blockchain-protocols protocol-id)
            protocol 
            (let 
                (
                    (protocol-risk (get risk-score protocol))
                    (user-tolerance (get risk-tolerance (unwrap! (map-get? yield-farmers user-id) err-invalid-user)))
                )
                (asserts! (<= protocol-risk user-tolerance) err-risk-too-high)
                
                ;; Create strategy
                (map-set yield-strategies strategy-id {
                    user-id: user-id,
                    protocol-id: protocol-id,
                    allocated-amount: allocated-amount,
                    target-yield: target-yield,
                    current-yield: (get current-apy protocol),
                    bridge-transactions: u0,
                    total-fees-paid: u0,
                    profit-generated: u0,
                    created-at: block-height,
                    last-rebalanced: block-height,
                    active: true
                })
                
                ;; Update user balance
                (map-set user-balances user-id (- user-balance allocated-amount))
                
                (var-set next-strategy-id (+ strategy-id u1))
                (ok strategy-id)
            )
            err-protocol-not-found
        )
    )
)

;; Execute Cross-Chain Bridge
(define-public (execute-bridge 
    (strategy-id uint) 
    (target-protocol-id uint) 
    (amount uint))
    (match (map-get? yield-strategies strategy-id)
        strategy 
        (let 
            (
                (user-id (get user-id strategy))
                (current-protocol (unwrap! (map-get? blockchain-protocols (get protocol-id strategy)) err-protocol-not-found))
                (target-protocol (unwrap! (map-get? blockchain-protocols target-protocol-id) err-protocol-not-found))
                (bridge-fee (get bridge-fee target-protocol))
                (gas-cost (get gas-cost target-protocol))
                (total-cost (+ bridge-fee gas-cost))
            )
            (asserts! (is-eq tx-sender (get owner (unwrap! (map-get? yield-farmers user-id) err-invalid-user))) err-unauthorized)
            (asserts! (>= (get allocated-amount strategy) (+ amount total-cost)) err-insufficient-balance)
            
            ;; Check if bridge improves after-fee yield
            (let 
                (
                    (current-net-yield (calculate-after-fee-yield 
                                          (get current-apy current-protocol)
                                          (get bridge-fee current-protocol)
                                          (get gas-cost current-protocol)))
                    (target-net-yield (calculate-after-fee-yield 
                                         (get current-apy target-protocol)
                                         bridge-fee
                                         gas-cost))
                )
                (asserts! (> target-net-yield current-net-yield) err-yield-too-low)
                
                ;; Update strategy with bridge execution
                (map-set yield-strategies strategy-id 
                    (merge strategy {
                        protocol-id: target-protocol-id,
                        allocated-amount: (- (get allocated-amount strategy) total-cost),
                        current-yield: (get current-apy target-protocol),
                        bridge-transactions: (+ (get bridge-transactions strategy) u1),
                        total-fees-paid: (+ (get total-fees-paid strategy) total-cost),
                        last-rebalanced: block-height
                    })
                )
                
                (ok target-net-yield)
            )
        )
        err-strategy-not-found
    )
)

;; Compound Returns
(define-public (compound-returns (strategy-id uint) (profit-amount uint))
    (match (map-get? yield-strategies strategy-id)
        strategy 
        (let 
            (
                (user-id (get user-id strategy))
                (farmer (unwrap! (map-get? yield-farmers user-id) err-invalid-user))
            )
            (asserts! (is-eq tx-sender (get owner farmer)) err-unauthorized)
            (asserts! (> profit-amount u0) err-invalid-amount)
            
            ;; Check if user has auto-compound enabled
            (if (get auto-compound farmer)
                (begin
                    ;; Reinvest profits
                    (map-set yield-strategies strategy-id 
                        (merge strategy {
                            allocated-amount: (+ (get allocated-amount strategy) profit-amount),
                            profit-generated: (+ (get profit-generated strategy) profit-amount),
                            last-rebalanced: block-height
                        })
                    )
                    
                    ;; Update user and global stats
                    (update-user-stats user-id profit-amount)
                    (var-set total-yield-generated (+ (var-get total-yield-generated) profit-amount))
                    
                    (ok profit-amount)
                )
                ;; Manual compounding - add to user balance
                (begin
                    (let 
                        (
                            (current-balance (default-to u0 (map-get? user-balances user-id)))
                        )
                        (map-set user-balances user-id (+ current-balance profit-amount))
                        (update-user-stats user-id profit-amount)
                        (var-set total-yield-generated (+ (var-get total-yield-generated) profit-amount))
                        (ok profit-amount)
                    )
                )
            )
        )
        err-strategy-not-found
    )
)

;; Withdraw Profits
(define-public (withdraw-profits (user-id uint) (amount uint))
    (let 
        (
            (user-balance (default-to u0 (map-get? user-balances user-id)))
            (farmer (unwrap! (map-get? yield-farmers user-id) err-invalid-user))
        )
        (asserts! (is-eq tx-sender (get owner farmer)) err-unauthorized)
        (asserts! (>= user-balance amount) err-insufficient-balance)
        (asserts! (> amount u0) err-invalid-amount)
        
        (map-set user-balances user-id (- user-balance amount))
        (ok amount)
    )
)

;; Update Protocol APY
(define-public (update-protocol-apy (protocol-id uint) (new-apy uint))
    (match (map-get? blockchain-protocols protocol-id)
        protocol 
        (begin
            (asserts! (is-eq tx-sender contract-owner) err-owner-only)
            (map-set blockchain-protocols protocol-id 
                (merge protocol {
                    current-apy: new-apy,
                    last-updated: block-height
                })
            )
            (ok new-apy)
        )
        err-protocol-not-found
    )
)

;; Read-only Functions

(define-read-only (get-yield-farmer (user-id uint))
    (map-get? yield-farmers user-id)
)

(define-read-only (get-protocol (protocol-id uint))
    (map-get? blockchain-protocols protocol-id)
)

(define-read-only (get-strategy (strategy-id uint))
    (map-get? yield-strategies strategy-id)
)

(define-read-only (get-user-balance (user-id uint))
    (default-to u0 (map-get? user-balances user-id))
)

(define-read-only (get-protocol-performance (protocol-id uint))
    (map-get? protocol-performance protocol-id)
)

(define-read-only (get-total-assets-managed)
    (var-get total-assets-managed)
)

(define-read-only (get-total-yield-generated)
    (var-get total-yield-generated)
)

(define-read-only (calculate-optimal-yield (protocol-id uint))
    (match (map-get? blockchain-protocols protocol-id)
        protocol 
        (calculate-after-fee-yield 
            (get current-apy protocol)
            (get bridge-fee protocol)
            (get gas-cost protocol)
        )
        u0
    )
)

(define-read-only (get-risk-assessment (protocol-id uint) (network-id uint))
    (map-get? risk-assessments { protocol-id: protocol-id, network-id: network-id })
)
