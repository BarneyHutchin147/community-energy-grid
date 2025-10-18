;; Community Energy Grid - Energy Exchange Contract
;; Manages peer-to-peer energy trading with dynamic pricing and carbon tracking

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INVALID_AMOUNT (err u402))
(define-constant ERR_INSUFFICIENT_BALANCE (err u403))
(define-constant ERR_INVALID_PRICE (err u404))
(define-constant ERR_ORDER_NOT_FOUND (err u405))
(define-constant ERR_INVALID_ENERGY_TYPE (err u406))
(define-constant ERR_ORDER_EXPIRED (err u407))
(define-constant ERR_SELF_TRADE (err u408))
(define-constant ERR_ALREADY_REGISTERED (err u409))
(define-constant ERR_NOT_REGISTERED (err u410))

;; Minimum trade amounts and prices
(define-constant MIN_ENERGY_AMOUNT u1)
(define-constant MIN_PRICE_PER_KWH u10)
(define-constant MAX_PRICE_PER_KWH u10000)
(define-constant CARBON_CREDIT_RATE u5) ;; 5 credits per 100 kWh renewable
(define-constant TRANSACTION_FEE_RATE u25) ;; 0.25% fee (25/10000)

;; Data Variables
(define-data-var next-order-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var total-energy-traded uint u0)
(define-data-var total-carbon-credits-issued uint u0)
(define-data-var base-energy-price uint u100) ;; Base price per kWh in microSTX

;; Energy types
(define-constant ENERGY_TYPE_SOLAR u1)
(define-constant ENERGY_TYPE_WIND u2)
(define-constant ENERGY_TYPE_HYDRO u3)
(define-constant ENERGY_TYPE_TRADITIONAL u4)

;; Data Maps

;; Prosumer registration and profiles
(define-map prosumer-registry
  principal
  {
    registered: bool,
    energy-capacity: uint, ;; in kWh
    carbon-credits: uint,
    total-energy-sold: uint,
    total-energy-bought: uint,
    reputation-score: uint, ;; 0-1000
    registration-block: uint
  }
)

;; Energy sell orders
(define-map sell-orders
  uint ;; order-id
  {
    seller: principal,
    energy-amount: uint, ;; in kWh
    price-per-kwh: uint, ;; in microSTX
    energy-type: uint,
    is-renewable: bool,
    created-block: uint,
    expires-block: uint,
    is-active: bool
  }
)

;; Energy buy orders
(define-map buy-orders
  uint ;; order-id
  {
    buyer: principal,
    energy-amount: uint,
    max-price-per-kwh: uint,
    preferred-energy-type: (optional uint),
    renewable-only: bool,
    created-block: uint,
    expires-block: uint,
    is-active: bool
  }
)

;; Transaction history
(define-map transactions
  uint ;; transaction-id
  {
    seller: principal,
    buyer: principal,
    energy-amount: uint,
    price-per-kwh: uint,
    total-amount: uint, ;; total STX amount
    energy-type: uint,
    is-renewable: bool,
    carbon-credits-issued: uint,
    transaction-block: uint,
    fee-amount: uint
  }
)

;; Price history for analytics
(define-map price-history
  uint ;; block height
  {
    avg-price: uint,
    volume: uint,
    renewable-premium: uint
  }
)

;; Carbon impact tracking
(define-map carbon-impact
  principal
  {
    total-renewable-energy: uint,
    total-carbon-saved: uint, ;; in kg CO2
    carbon-credits-earned: uint
  }
)

;; Private Functions

;; Calculate transaction fee
(define-private (calculate-fee (amount uint))
  (/ (* amount TRANSACTION_FEE_RATE) u10000)
)

;; Calculate carbon credits for renewable energy
(define-private (calculate-carbon-credits (energy-amount uint) (is-renewable bool))
  (if is-renewable
    (/ (* energy-amount CARBON_CREDIT_RATE) u100)
    u0
  )
)

;; Update base price based on market activity
(define-private (update-base-price (new-trades uint) (avg-price uint))
  (let ((current-price (var-get base-energy-price)))
    (if (> new-trades u10)
      (var-set base-energy-price 
        (/ (+ (* current-price u7) (* avg-price u3)) u10)
      )
      true
    )
  )
)

;; Validate energy type
(define-private (is-valid-energy-type (energy-type uint))
  (or
    (is-eq energy-type ENERGY_TYPE_SOLAR)
    (is-eq energy-type ENERGY_TYPE_WIND)
    (is-eq energy-type ENERGY_TYPE_HYDRO)
    (is-eq energy-type ENERGY_TYPE_TRADITIONAL)
  )
)

;; Check if order is expired
(define-private (is-order-expired (expires-block uint))
  (> stacks-block-height expires-block)
)

;; Public Functions

;; Register as a prosumer
(define-public (register-prosumer (energy-capacity uint))
  (let ((existing-registration (map-get? prosumer-registry tx-sender)))
    (asserts! (is-none existing-registration) ERR_ALREADY_REGISTERED)
    (asserts! (> energy-capacity u0) ERR_INVALID_AMOUNT)
    (ok (map-set prosumer-registry tx-sender {
      registered: true,
      energy-capacity: energy-capacity,
      carbon-credits: u0,
      total-energy-sold: u0,
      total-energy-bought: u0,
      reputation-score: u500, ;; Start with medium reputation
      registration-block: stacks-block-height
    }))
  )
)

;; Create a sell order
(define-public (create-sell-order 
  (energy-amount uint) 
  (price-per-kwh uint) 
  (energy-type uint) 
  (is-renewable bool)
  (duration-blocks uint))
  (let (
    (order-id (var-get next-order-id))
    (prosumer-data (unwrap! (map-get? prosumer-registry tx-sender) ERR_NOT_REGISTERED))
  )
    (asserts! (>= energy-amount MIN_ENERGY_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (and (>= price-per-kwh MIN_PRICE_PER_KWH) 
                   (<= price-per-kwh MAX_PRICE_PER_KWH)) ERR_INVALID_PRICE)
    (asserts! (is-valid-energy-type energy-type) ERR_INVALID_ENERGY_TYPE)
    (asserts! (<= energy-amount (get energy-capacity prosumer-data)) ERR_INSUFFICIENT_BALANCE)
    
    (map-set sell-orders order-id {
      seller: tx-sender,
      energy-amount: energy-amount,
      price-per-kwh: price-per-kwh,
      energy-type: energy-type,
      is-renewable: is-renewable,
      created-block: stacks-block-height,
      expires-block: (+ stacks-block-height duration-blocks),
      is-active: true
    })
    
    (var-set next-order-id (+ order-id u1))
    (ok order-id)
  )
)

;; Create a buy order
(define-public (create-buy-order 
  (energy-amount uint) 
  (max-price-per-kwh uint) 
  (preferred-energy-type (optional uint))
  (renewable-only bool)
  (duration-blocks uint))
  (let (
    (order-id (var-get next-order-id))
    (prosumer-data (unwrap! (map-get? prosumer-registry tx-sender) ERR_NOT_REGISTERED))
    (total-cost (* energy-amount max-price-per-kwh))
  )
    (asserts! (>= energy-amount MIN_ENERGY_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (and (>= max-price-per-kwh MIN_PRICE_PER_KWH) 
                   (<= max-price-per-kwh MAX_PRICE_PER_KWH)) ERR_INVALID_PRICE)
    
    ;; Check if buyer has sufficient STX balance (simplified check)
    (asserts! (>= (stx-get-balance tx-sender) total-cost) ERR_INSUFFICIENT_BALANCE)
    
    (map-set buy-orders order-id {
      buyer: tx-sender,
      energy-amount: energy-amount,
      max-price-per-kwh: max-price-per-kwh,
      preferred-energy-type: preferred-energy-type,
      renewable-only: renewable-only,
      created-block: stacks-block-height,
      expires-block: (+ stacks-block-height duration-blocks),
      is-active: true
    })
    
    (var-set next-order-id (+ order-id u1))
    (ok order-id)
  )
)

;; Execute a trade between sell and buy orders
(define-public (execute-trade (sell-order-id uint) (buy-order-id uint))
  (let (
    (sell-order (unwrap! (map-get? sell-orders sell-order-id) ERR_ORDER_NOT_FOUND))
    (buy-order (unwrap! (map-get? buy-orders buy-order-id) ERR_ORDER_NOT_FOUND))
    (seller (get seller sell-order))
    (buyer (get buyer buy-order))
    (transaction-id (var-get next-transaction-id))
  )
    ;; Validation checks
    (asserts! (not (is-eq seller buyer)) ERR_SELF_TRADE)
    (asserts! (get is-active sell-order) ERR_ORDER_NOT_FOUND)
    (asserts! (get is-active buy-order) ERR_ORDER_NOT_FOUND)
    (asserts! (not (is-order-expired (get expires-block sell-order))) ERR_ORDER_EXPIRED)
    (asserts! (not (is-order-expired (get expires-block buy-order))) ERR_ORDER_EXPIRED)
    
    ;; Price and energy type compatibility checks
    (asserts! (<= (get price-per-kwh sell-order) (get max-price-per-kwh buy-order)) ERR_INVALID_PRICE)
    
    ;; Check renewable energy requirement
    (asserts! (or (not (get renewable-only buy-order)) 
                  (get is-renewable sell-order)) ERR_INVALID_ENERGY_TYPE)
    
    (let (
      (trade-amount (if (<= (get energy-amount sell-order) (get energy-amount buy-order))
                      (get energy-amount sell-order)
                      (get energy-amount buy-order)))
      (price-per-kwh (get price-per-kwh sell-order))
      (total-payment (* trade-amount price-per-kwh))
      (fee-amount (calculate-fee total-payment))
      (seller-amount (- total-payment fee-amount))
      (carbon-credits (calculate-carbon-credits trade-amount (get is-renewable sell-order)))
    )
      
      ;; Execute payment
      (try! (stx-transfer? total-payment buyer seller))
      
      ;; Update order quantities
      (map-set sell-orders sell-order-id
        (merge sell-order {
          energy-amount: (- (get energy-amount sell-order) trade-amount),
          is-active: (> (- (get energy-amount sell-order) trade-amount) u0)
        })
      )
      
      (map-set buy-orders buy-order-id
        (merge buy-order {
          energy-amount: (- (get energy-amount buy-order) trade-amount),
          is-active: (> (- (get energy-amount buy-order) trade-amount) u0)
        })
      )
      
      ;; Record transaction
      (map-set transactions transaction-id {
        seller: seller,
        buyer: buyer,
        energy-amount: trade-amount,
        price-per-kwh: price-per-kwh,
        total-amount: total-payment,
        energy-type: (get energy-type sell-order),
        is-renewable: (get is-renewable sell-order),
        carbon-credits-issued: carbon-credits,
        transaction-block: stacks-block-height,
        fee-amount: fee-amount
      })
      
      ;; Update prosumer statistics
      (update-prosumer-stats seller buyer trade-amount carbon-credits)
      
      ;; Update global statistics
      (var-set total-energy-traded (+ (var-get total-energy-traded) trade-amount))
      (var-set total-carbon-credits-issued (+ (var-get total-carbon-credits-issued) carbon-credits))
      (var-set next-transaction-id (+ transaction-id u1))
      
      (ok transaction-id)
    )
  )
)

;; Update prosumer statistics after trade
(define-private (update-prosumer-stats (seller principal) (buyer principal) (energy-amount uint) (carbon-credits uint))
  (let (
    (seller-data (unwrap-panic (map-get? prosumer-registry seller)))
    (buyer-data (unwrap-panic (map-get? prosumer-registry buyer)))
  )
    ;; Update seller stats
    (map-set prosumer-registry seller
      (merge seller-data {
        total-energy-sold: (+ (get total-energy-sold seller-data) energy-amount),
        carbon-credits: (+ (get carbon-credits seller-data) carbon-credits),
        reputation-score: (if (> (+ (get reputation-score seller-data) u10) u1000) 
                           u1000 
                           (+ (get reputation-score seller-data) u10))
      })
    )
    
    ;; Update buyer stats
    (map-set prosumer-registry buyer
      (merge buyer-data {
        total-energy-bought: (+ (get total-energy-bought buyer-data) energy-amount),
        reputation-score: (if (> (+ (get reputation-score buyer-data) u5) u1000) 
                           u1000 
                           (+ (get reputation-score buyer-data) u5))
      })
    )
    
    ;; Update carbon impact for seller
    (match (map-get? carbon-impact seller)
      existing-impact
        (map-set carbon-impact seller
          (merge existing-impact {
            total-renewable-energy: (+ (get total-renewable-energy existing-impact) energy-amount),
            carbon-credits-earned: (+ (get carbon-credits-earned existing-impact) carbon-credits)
          })
        )
      (map-set carbon-impact seller {
        total-renewable-energy: energy-amount,
        total-carbon-saved: (* energy-amount u2), ;; Assuming 2kg CO2 saved per kWh
        carbon-credits-earned: carbon-credits
      })
    )
  )
)

;; Cancel an order (sell or buy)
(define-public (cancel-sell-order (order-id uint))
  (let ((order (unwrap! (map-get? sell-orders order-id) ERR_ORDER_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get seller order)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active order) ERR_ORDER_NOT_FOUND)
    
    (map-set sell-orders order-id
      (merge order { is-active: false })
    )
    (ok true)
  )
)

(define-public (cancel-buy-order (order-id uint))
  (let ((order (unwrap! (map-get? buy-orders order-id) ERR_ORDER_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get buyer order)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active order) ERR_ORDER_NOT_FOUND)
    
    (map-set buy-orders order-id
      (merge order { is-active: false })
    )
    (ok true)
  )
)

;; Read-only functions for data access
(define-read-only (get-prosumer-profile (prosumer principal))
  (map-get? prosumer-registry prosumer)
)

(define-read-only (get-sell-order (order-id uint))
  (map-get? sell-orders order-id)
)

(define-read-only (get-buy-order (order-id uint))
  (map-get? buy-orders order-id)
)

(define-read-only (get-transaction (transaction-id uint))
  (map-get? transactions transaction-id)
)

(define-read-only (get-carbon-impact (prosumer principal))
  (map-get? carbon-impact prosumer)
)

(define-read-only (get-market-stats)
  {
    total-energy-traded: (var-get total-energy-traded),
    total-carbon-credits: (var-get total-carbon-credits-issued),
    base-price: (var-get base-energy-price),
    next-order-id: (var-get next-order-id),
    next-transaction-id: (var-get next-transaction-id)
  }
)

(define-read-only (get-current-price)
  (var-get base-energy-price)
)
