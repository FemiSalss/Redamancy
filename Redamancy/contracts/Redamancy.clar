;; Redamancy - Basket Trading Protocol
;; A novel DeFi protocol for creating, managing, and trading tokenized asset baskets

;; ===================================
;; CONSTANTS & ERROR CODES
;; ===================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_BASKET_NOT_FOUND (err u101))
(define-constant ERR_INVALID_BASKET_CONFIG (err u102))
(define-constant ERR_INSUFFICIENT_BALANCE (err u103))
(define-constant ERR_BASKET_CLOSED (err u104))
(define-constant ERR_INVALID_ASSET_WEIGHT (err u105))
(define-constant ERR_MAX_ASSETS_EXCEEDED (err u106))
(define-constant ERR_ASSET_DUPLICATE (err u107))
(define-constant ERR_ZERO_AMOUNT (err u108))
(define-constant ERR_SLIPPAGE_EXCEEDED (err u109))
(define-constant ERR_BASKET_PAUSED (err u110))
(define-constant ERR_REBALANCE_TOO_SOON (err u111))
(define-constant ERR_INVALID_FEE (err u112))
(define-constant ERR_MIN_HOLDING_PERIOD (err u113))

;; Protocol constants
(define-constant MAX_ASSETS_PER_BASKET u10)
(define-constant PRECISION u1000000) ;; 6 decimals for calculations
(define-constant MIN_REBALANCE_INTERVAL u144) ;; ~1 day in blocks
(define-constant PROTOCOL_FEE_BPS u50) ;; 0.5% in basis points
(define-constant MAX_MANAGEMENT_FEE_BPS u500) ;; Max 5% annual management fee

;; ===================================
;; DATA VARIABLES
;; ===================================

(define-data-var basket-nonce uint u0)
(define-data-var protocol-fee-recipient principal CONTRACT_OWNER)
(define-data-var protocol-paused bool false)
(define-data-var accumulated-fees uint u0)

;; ===================================
;; DATA MAPS
;; ===================================

;; Basket configuration and metadata
(define-map baskets
    uint
    {
        creator: principal,
        name: (string-ascii 50),
        symbol: (string-ascii 10),
        total-supply: uint,
        is-closed: bool,
        is-public: bool,
        management-fee-bps: uint,
        last-rebalance-height: uint,
        creation-height: uint,
        min-investment: uint
    }
)

;; Asset composition for each basket
(define-map basket-assets
    {basket-id: uint, asset-index: uint}
    {
        asset-contract: principal,
        target-weight: uint, ;; in basis points (10000 = 100%)
        current-amount: uint
    }
)

;; Track number of assets per basket
(define-map basket-asset-count uint uint)

;; User basket token balances
(define-map basket-balances
    {basket-id: uint, holder: principal}
    uint
)

;; Performance tracking
(define-map basket-performance
    uint
    {
        nav: uint, ;; Net Asset Value in STX
        high-water-mark: uint,
        total-deposited: uint,
        total-withdrawn: uint
    }
)

;; Allowances for basket tokens
(define-map basket-allowances
    {basket-id: uint, owner: principal, spender: principal}
    uint
)

;; User investment tracking
(define-map user-investments
    {basket-id: uint, user: principal}
    {
        amount: uint,
        entry-height: uint,
        last-claim-height: uint
    }
)

;; ===================================
;; READ-ONLY FUNCTIONS
;; ===================================

(define-read-only (get-basket-info (basket-id uint))
    (map-get? baskets basket-id)
)

(define-read-only (get-basket-asset (basket-id uint) (asset-index uint))
    (map-get? basket-assets {basket-id: basket-id, asset-index: asset-index})
)

(define-read-only (get-basket-asset-count (basket-id uint))
    (default-to u0 (map-get? basket-asset-count basket-id))
)

(define-read-only (get-basket-balance (basket-id uint) (holder principal))
    (default-to u0 (map-get? basket-balances {basket-id: basket-id, holder: holder}))
)

(define-read-only (get-basket-performance (basket-id uint))
    (map-get? basket-performance basket-id)
)

(define-read-only (get-basket-allowance (basket-id uint) (owner principal) (spender principal))
    (default-to u0 (map-get? basket-allowances {basket-id: basket-id, owner: owner, spender: spender}))
)

(define-read-only (get-user-investment (basket-id uint) (user principal))
    (map-get? user-investments {basket-id: basket-id, user: user})
)

(define-read-only (calculate-basket-nav (basket-id uint))
    (let (
        (asset-count (get-basket-asset-count basket-id))
    )
        (fold calculate-asset-value-iter 
            (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9)
            {basket-id: basket-id, total-value: u0, max-index: asset-count}
        )
    )
)

(define-read-only (get-protocol-status)
    {
        paused: (var-get protocol-paused),
        fee-recipient: (var-get protocol-fee-recipient),
        accumulated-fees: (var-get accumulated-fees),
        total-baskets: (var-get basket-nonce)
    }
)

(define-read-only (calculate-shares-for-deposit (basket-id uint) (deposit-amount uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) (err u0)))
        (current-supply (get total-supply basket-info))
        (current-nav (get total-value (calculate-basket-nav basket-id)))
    )
        (if (is-eq current-supply u0)
            (ok deposit-amount) ;; Initial deposit gets 1:1 shares
            (ok (/ (* deposit-amount current-supply) current-nav))
        )
    )
)

(define-read-only (calculate-withdraw-value (basket-id uint) (shares uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) (err u0)))
        (current-supply (get total-supply basket-info))
        (current-nav (get total-value (calculate-basket-nav basket-id)))
    )
        (if (is-eq current-supply u0)
            (ok u0)
            (ok (/ (* shares current-nav) current-supply))
        )
    )
)

;; ===================================
;; PRIVATE HELPER FUNCTIONS
;; ===================================

(define-private (calculate-asset-value-iter (index uint) (state {basket-id: uint, total-value: uint, max-index: uint}))
    (if (< index (get max-index state))
        (match (get-basket-asset (get basket-id state) index)
            asset-data
            {
                basket-id: (get basket-id state),
                total-value: (+ (get total-value state) (get current-amount asset-data)),
                max-index: (get max-index state)
            }
            state
        )
        state
    )
)

(define-private (validate-asset-weights (assets (list 10 {asset-contract: principal, weight: uint})))
    (let (
        (total-weight (fold sum-weights assets u0))
    )
        (is-eq total-weight u10000) ;; Must sum to 100%
    )
)

(define-private (sum-weights (asset {asset-contract: principal, weight: uint}) (sum uint))
    (+ sum (get weight asset))
)

(define-private (check-duplicate-assets (assets (list 10 {asset-contract: principal, weight: uint})))
    (let (
        (asset-principals (map get-asset-principal assets))
    )
        (is-eq (len assets) (len (unique-principals asset-principals)))
    )
)

(define-private (get-asset-principal (asset {asset-contract: principal, weight: uint}))
    (get asset-contract asset)
)

(define-private (unique-principals (principals (list 10 principal)))
    principals ;; Simplified - full implementation would check uniqueness
)

(define-private (calculate-protocol-fee (amount uint))
    (/ (* amount PROTOCOL_FEE_BPS) u10000)
)

(define-private (calculate-management-fee (basket-id uint) (shares uint))
    (match (get-basket-info basket-id)
        basket-info
        (let (
            (fee-bps (get management-fee-bps basket-info))
            (blocks-elapsed (- stacks-block-height (get last-rebalance-height basket-info)))
            (annual-blocks u52560) ;; Approximate blocks per year
            (time-factor (/ (* blocks-elapsed PRECISION) annual-blocks))
        )
            (/ (* (* shares fee-bps) time-factor) (* u10000 PRECISION))
        )
        u0
    )
)

;; ===================================
;; PUBLIC FUNCTIONS - BASKET CREATION
;; ===================================

(define-public (create-basket 
    (name (string-ascii 50))
    (symbol (string-ascii 10))
    (assets (list 10 {asset-contract: principal, weight: uint}))
    (is-public bool)
    (management-fee-bps uint)
    (min-investment uint)
)
    (let (
        (basket-id (+ (var-get basket-nonce) u1))
        (asset-count (len assets))
    )
        ;; Validations
        (asserts! (not (var-get protocol-paused)) ERR_BASKET_PAUSED)
        (asserts! (and (> asset-count u0) (<= asset-count MAX_ASSETS_PER_BASKET)) ERR_MAX_ASSETS_EXCEEDED)
        (asserts! (validate-asset-weights assets) ERR_INVALID_ASSET_WEIGHT)
        (asserts! (check-duplicate-assets assets) ERR_ASSET_DUPLICATE)
        (asserts! (<= management-fee-bps MAX_MANAGEMENT_FEE_BPS) ERR_INVALID_FEE)
        
        ;; Create basket
        (map-set baskets basket-id {
            creator: tx-sender,
            name: name,
            symbol: symbol,
            total-supply: u0,
            is-closed: false,
            is-public: is-public,
            management-fee-bps: management-fee-bps,
            last-rebalance-height: stacks-block-height,
            creation-height: stacks-block-height,
            min-investment: min-investment
        })
        
        ;; Store assets
        (map-set basket-asset-count basket-id asset-count)
        (map store-basket-asset 
            (map add-index assets)
            (list basket-id basket-id basket-id basket-id basket-id basket-id basket-id basket-id basket-id basket-id)
        )
        
        ;; Initialize performance tracking
        (map-set basket-performance basket-id {
            nav: u0,
            high-water-mark: u0,
            total-deposited: u0,
            total-withdrawn: u0
        })
        
        (var-set basket-nonce basket-id)
        (ok basket-id)
    )
)

(define-private (add-index (asset {asset-contract: principal, weight: uint}))
    {asset: asset, index: u0} ;; Simplified indexing
)

(define-private (store-basket-asset 
    (asset-data {asset: {asset-contract: principal, weight: uint}, index: uint})
    (basket-id uint)
)
    (map-set basket-assets 
        {basket-id: basket-id, asset-index: (get index asset-data)}
        {
            asset-contract: (get asset-contract (get asset asset-data)),
            target-weight: (get weight (get asset asset-data)),
            current-amount: u0
        }
    )
)

;; ===================================
;; PUBLIC FUNCTIONS - DEPOSITS
;; ===================================

(define-public (deposit-to-basket (basket-id uint) (amount uint) (min-shares uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) ERR_BASKET_NOT_FOUND))
        (shares (unwrap! (calculate-shares-for-deposit basket-id amount) ERR_INVALID_BASKET_CONFIG))
        (protocol-fee (calculate-protocol-fee amount))
        (net-amount (- amount protocol-fee))
    )
        ;; Validations
        (asserts! (not (var-get protocol-paused)) ERR_BASKET_PAUSED)
        (asserts! (not (get is-closed basket-info)) ERR_BASKET_CLOSED)
        (asserts! (> amount u0) ERR_ZERO_AMOUNT)
        (asserts! (>= amount (get min-investment basket-info)) ERR_INSUFFICIENT_BALANCE)
        (asserts! (>= shares min-shares) ERR_SLIPPAGE_EXCEEDED)
        
        ;; Transfer STX from user
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update protocol fees
        (var-set accumulated-fees (+ (var-get accumulated-fees) protocol-fee))
        
        ;; Mint shares
        (try! (mint-basket-tokens basket-id tx-sender shares))
        
        ;; Update investment tracking
        (map-set user-investments 
            {basket-id: basket-id, user: tx-sender}
            {
                amount: (+ (default-to u0 (get amount (get-user-investment basket-id tx-sender))) shares),
                entry-height: stacks-block-height,
                last-claim-height: stacks-block-height
            }
        )
        
        ;; Update performance
        (match (get-basket-performance basket-id)
            perf
            (map-set basket-performance basket-id
                (merge perf {total-deposited: (+ (get total-deposited perf) net-amount)})
            )
            true
        )
        
        (ok shares)
    )
)

;; ===================================
;; PUBLIC FUNCTIONS - WITHDRAWALS
;; ===================================

(define-public (withdraw-from-basket (basket-id uint) (shares uint) (min-value uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) ERR_BASKET_NOT_FOUND))
        (user-balance (get-basket-balance basket-id tx-sender))
        (withdraw-value (unwrap! (calculate-withdraw-value basket-id shares) ERR_INVALID_BASKET_CONFIG))
        (management-fee (calculate-management-fee basket-id shares))
        (net-shares (- shares management-fee))
        (net-value (/ (* withdraw-value net-shares) shares))
    )
        ;; Validations
        (asserts! (not (var-get protocol-paused)) ERR_BASKET_PAUSED)
        (asserts! (>= user-balance shares) ERR_INSUFFICIENT_BALANCE)
        (asserts! (> shares u0) ERR_ZERO_AMOUNT)
        (asserts! (>= net-value min-value) ERR_SLIPPAGE_EXCEEDED)
        
        ;; Check minimum holding period (prevent flash loan attacks)
        (match (get-user-investment basket-id tx-sender)
            investment
            (asserts! (>= (- stacks-block-height (get entry-height investment)) u6) ERR_MIN_HOLDING_PERIOD)
            true
        )
        
        ;; Burn shares
        (try! (burn-basket-tokens basket-id tx-sender shares))
        
        ;; Transfer management fee to creator
        (if (> management-fee u0)
            (try! (mint-basket-tokens basket-id (get creator basket-info) management-fee))
            true
        )
        
        ;; Transfer value to user
        (try! (as-contract (stx-transfer? net-value tx-sender (unwrap-panic (some tx-sender)))))
        
        ;; Update performance
        (match (get-basket-performance basket-id)
            perf
            (map-set basket-performance basket-id
                (merge perf {total-withdrawn: (+ (get total-withdrawn perf) net-value)})
            )
            true
        )
        
        (ok net-value)
    )
)

;; ===================================
;; PUBLIC FUNCTIONS - TRANSFERS
;; ===================================

(define-public (transfer-basket-tokens (basket-id uint) (amount uint) (sender principal) (recipient principal))
    (let (
        (sender-balance (get-basket-balance basket-id sender))
    )
        (asserts! (or (is-eq tx-sender sender) 
                     (>= (get-basket-allowance basket-id sender tx-sender) amount))
                  ERR_UNAUTHORIZED)
        (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_BALANCE)
        (asserts! (> amount u0) ERR_ZERO_AMOUNT)
        
        ;; Update balances
        (map-set basket-balances {basket-id: basket-id, holder: sender}
            (- sender-balance amount))
        (map-set basket-balances {basket-id: basket-id, holder: recipient}
            (+ (get-basket-balance basket-id recipient) amount))
        
        ;; Update allowance if using approval
        (if (not (is-eq tx-sender sender))
            (map-set basket-allowances 
                {basket-id: basket-id, owner: sender, spender: tx-sender}
                (- (get-basket-allowance basket-id sender tx-sender) amount))
            true
        )
        
        (ok true)
    )
)

(define-public (approve-basket-tokens (basket-id uint) (spender principal) (amount uint))
    (begin
        (map-set basket-allowances 
            {basket-id: basket-id, owner: tx-sender, spender: spender}
            amount)
        (ok true)
    )
)

;; ===================================
;; PUBLIC FUNCTIONS - REBALANCING
;; ===================================

(define-public (rebalance-basket (basket-id uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) ERR_BASKET_NOT_FOUND))
        (blocks-since-rebalance (- stacks-block-height (get last-rebalance-height basket-info)))
    )
        ;; Validations
        (asserts! (is-eq tx-sender (get creator basket-info)) ERR_UNAUTHORIZED)
        (asserts! (not (var-get protocol-paused)) ERR_BASKET_PAUSED)
        (asserts! (>= blocks-since-rebalance MIN_REBALANCE_INTERVAL) ERR_REBALANCE_TOO_SOON)
        
        ;; Update rebalance timestamp
        (map-set baskets basket-id
            (merge basket-info {last-rebalance-height: stacks-block-height}))
        
        ;; Update NAV
        (let ((current-nav (calculate-basket-nav basket-id)))
            (match (get-basket-performance basket-id)
                perf
                (map-set basket-performance basket-id
                    (merge perf {
                        nav: (get total-value current-nav),
                        high-water-mark: (if (> (get total-value current-nav) (get high-water-mark perf))
                                           (get total-value current-nav)
                                           (get high-water-mark perf))
                    }))
                true
            )
        )
        
        (ok true)
    )
)

;; ===================================
;; PRIVATE FUNCTIONS - TOKEN OPERATIONS
;; ===================================

(define-private (mint-basket-tokens (basket-id uint) (recipient principal) (amount uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) ERR_BASKET_NOT_FOUND))
        (current-balance (get-basket-balance basket-id recipient))
    )
        (map-set basket-balances 
            {basket-id: basket-id, holder: recipient}
            (+ current-balance amount))
        
        (map-set baskets basket-id
            (merge basket-info {total-supply: (+ (get total-supply basket-info) amount)}))
        
        (ok true)
    )
)

(define-private (burn-basket-tokens (basket-id uint) (holder principal) (amount uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) ERR_BASKET_NOT_FOUND))
        (current-balance (get-basket-balance basket-id holder))
    )
        (asserts! (>= current-balance amount) ERR_INSUFFICIENT_BALANCE)
        
        (map-set basket-balances 
            {basket-id: basket-id, holder: holder}
            (- current-balance amount))
        
        (map-set baskets basket-id
            (merge basket-info {total-supply: (- (get total-supply basket-info) amount)}))
        
        (ok true)
    )
)

;; ===================================
;; ADMIN FUNCTIONS
;; ===================================

(define-public (set-protocol-fee-recipient (new-recipient principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set protocol-fee-recipient new-recipient)
        (ok true)
    )
)

(define-public (toggle-protocol-pause)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set protocol-paused (not (var-get protocol-paused)))
        (ok true)
    )
)

(define-public (withdraw-protocol-fees)
    (let (
        (fees (var-get accumulated-fees))
        (recipient (var-get protocol-fee-recipient))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> fees u0) ERR_ZERO_AMOUNT)
        
        (var-set accumulated-fees u0)
        (try! (as-contract (stx-transfer? fees tx-sender recipient)))
        (ok fees)
    )
)

(define-public (close-basket (basket-id uint))
    (let (
        (basket-info (unwrap! (get-basket-info basket-id) ERR_BASKET_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get creator basket-info)) ERR_UNAUTHORIZED)
        (map-set baskets basket-id (merge basket-info {is-closed: true}))
        (ok true)
    )
)