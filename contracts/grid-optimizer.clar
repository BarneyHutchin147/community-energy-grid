;; Community Energy Grid - Grid Optimizer Contract
;; Manages supply/demand balancing, energy storage incentives, and emergency distribution

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u501))
(define-constant ERR_INVALID_AMOUNT (err u502))
(define-constant ERR_INSUFFICIENT_CAPACITY (err u503))
(define-constant ERR_INVALID_NODE (err u504))
(define-constant ERR_NODE_NOT_FOUND (err u505))
(define-constant ERR_EMERGENCY_ACTIVE (err u506))
(define-constant ERR_STORAGE_FULL (err u507))
(define-constant ERR_INSUFFICIENT_STORAGE (err u508))
(define-constant ERR_INVALID_PRIORITY (err u509))
(define-constant ERR_UTILITY_NOT_REGISTERED (err u510))

;; Grid management constants
(define-constant MAX_GRID_CAPACITY u100000) ;; 100,000 kWh max capacity
(define-constant MIN_GRID_RESERVE u10000) ;; 10,000 kWh minimum reserve
(define-constant EMERGENCY_THRESHOLD u15000) ;; Emergency trigger at 15,000 kWh
(define-constant PEAK_DEMAND_MULTIPLIER u150) ;; 1.5x normal demand during peak
(define-constant STORAGE_INCENTIVE_RATE u20) ;; 0.20% incentive for storage
(define-constant LOAD_BALANCING_FEE u5) ;; 0.05% fee for balancing services

;; Priority levels for emergency distribution
(define-constant PRIORITY_CRITICAL u1) ;; Hospitals, emergency services
(define-constant PRIORITY_ESSENTIAL u2) ;; Schools, government buildings
(define-constant PRIORITY_RESIDENTIAL u3) ;; Residential areas
(define-constant PRIORITY_COMMERCIAL u4) ;; Commercial/industrial

;; Grid status constants
(define-constant GRID_STATUS_NORMAL u1)
(define-constant GRID_STATUS_HIGH_DEMAND u2)
(define-constant GRID_STATUS_EMERGENCY u3)
(define-constant GRID_STATUS_MAINTENANCE u4)

;; Data Variables
(define-data-var total-grid-capacity uint u0)
(define-data-var current-demand uint u0)
(define-data-var current-supply uint u0)
(define-data-var grid-status uint GRID_STATUS_NORMAL)
(define-data-var emergency-active bool false)
(define-data-var next-node-id uint u1)
(define-data-var total-storage-capacity uint u0)
(define-data-var current-storage-level uint u0)
(define-data-var peak-demand-forecast uint u0)
(define-data-var grid-efficiency-score uint u850) ;; Start at 85% efficiency

;; Data Maps

;; Grid nodes (distribution points)
(define-map grid-nodes
  uint ;; node-id
  {
    owner: principal,
    location: (string-ascii 50),
    capacity: uint, ;; in kWh
    current-load: uint,
    energy-type: uint, ;; renewable source type
    is-active: bool,
    priority-level: uint,
    last-maintenance: uint, ;; block height
    efficiency-rating: uint ;; 0-1000
  }
)

;; Energy storage systems
(define-map storage-systems
  uint ;; node-id
  {
    owner: principal,
    storage-capacity: uint,
    current-level: uint,
    charge-rate: uint, ;; kWh per hour
    discharge-rate: uint,
    battery-type: uint, ;; 1=lithium, 2=flow, 3=mechanical
    efficiency: uint, ;; storage efficiency percentage
    incentives-earned: uint,
    last-updated: uint
  }
)

;; Demand forecasting data
(define-map demand-forecast
  uint ;; time-period (hour of day)
  {
    historical-average: uint,
    predicted-demand: uint,
    confidence-level: uint, ;; 0-100%
    weather-factor: uint, ;; adjustment for weather
    seasonal-adjustment: uint
  }
)

;; Utility company integration
(define-map utility-partners
  principal
  {
    company-name: (string-ascii 50),
    grid-connection-capacity: uint,
    is-authorized: bool,
    cooperation-score: uint, ;; 0-1000
    last-sync: uint,
    emergency-contact: bool
  }
)

;; Load balancing history
(define-map load-balancing-events
  uint ;; event-id
  {
    triggered-by: principal,
    event-type: uint, ;; 1=rebalance, 2=storage, 3=emergency
    nodes-affected: uint,
    energy-redistributed: uint,
    cost-savings: uint,
    event-block: uint,
    duration-blocks: uint
  }
)

;; Emergency response protocols
(define-map emergency-protocols
  uint ;; protocol-id
  {
    trigger-condition: uint,
    response-actions: uint, ;; bitmask of actions
    priority-areas: uint, ;; bitmask of priority zones
    resource-allocation: uint,
    estimated-duration: uint,
    auto-restore-threshold: uint
  }
)

;; Grid performance metrics
(define-map performance-metrics
  uint ;; block-height
  {
    total-demand: uint,
    total-supply: uint,
    grid-efficiency: uint,
    renewable-percentage: uint,
    storage-utilization: uint,
    emergency-events: uint,
    cost-savings: uint
  }
)

;; Private Functions

;; Calculate grid load percentage
(define-private (calculate-load-percentage)
  (let ((total-cap (var-get total-grid-capacity)))
    (if (> total-cap u0)
      (/ (* (var-get current-demand) u100) total-cap)
      u0
    )
  )
)

;; Calculate storage incentive amount
(define-private (calculate-storage-incentive (energy-stored uint))
  (/ (* energy-stored STORAGE_INCENTIVE_RATE) u10000)
)

;; Check if emergency conditions are met
(define-private (check-emergency-conditions)
  (let ((current-load (calculate-load-percentage)))
    (or
      (> current-load u90) ;; Over 90% capacity
      (< (var-get current-supply) EMERGENCY_THRESHOLD)
      (var-get emergency-active)
    )
  )
)

;; Calculate grid efficiency based on supply/demand balance
(define-private (calculate-grid-efficiency)
  (let (
    (supply (var-get current-supply))
    (demand (var-get current-demand))
  )
    (if (and (> supply u0) (> demand u0))
      (if (<= demand supply)
        (if (> (+ u800 (/ (* (- supply demand) u200) demand)) u1000)
         u1000
         (+ u800 (/ (* (- supply demand) u200) demand)))
        (if (< (- u800 (/ (* (- demand supply) u200) supply)) u500)
         u500
         (- u800 (/ (* (- demand supply) u200) supply)))
      )
      u500 ;; Default efficiency if no data
    )
  )
)

;; Update grid status based on current conditions
(define-private (update-grid-status)
  (let ((load-pct (calculate-load-percentage)))
    (if (check-emergency-conditions)
      (var-set grid-status GRID_STATUS_EMERGENCY)
      (if (> load-pct u75)
        (var-set grid-status GRID_STATUS_HIGH_DEMAND)
        (var-set grid-status GRID_STATUS_NORMAL)
      )
    )
  )
)

;; Public Functions

;; Register a new grid node
(define-public (register-grid-node 
  (location (string-ascii 50))
  (capacity uint)
  (energy-type uint)
  (priority-level uint))
  (let ((node-id (var-get next-node-id)))
    (asserts! (> capacity u0) ERR_INVALID_AMOUNT)
    (asserts! (and (>= priority-level PRIORITY_CRITICAL)
                   (<= priority-level PRIORITY_COMMERCIAL)) ERR_INVALID_PRIORITY)
    
    (map-set grid-nodes node-id {
      owner: tx-sender,
      location: location,
      capacity: capacity,
      current-load: u0,
      energy-type: energy-type,
      is-active: true,
      priority-level: priority-level,
      last-maintenance: stacks-block-height,
      efficiency-rating: u900 ;; Start with 90% efficiency
    })
    
    ;; Update total grid capacity
    (var-set total-grid-capacity (+ (var-get total-grid-capacity) capacity))
    (var-set next-node-id (+ node-id u1))
    
    (ok node-id)
  )
)

;; Register energy storage system
(define-public (register-storage-system
  (node-id uint)
  (storage-capacity uint)
  (charge-rate uint)
  (discharge-rate uint)
  (battery-type uint))
  (let ((node (unwrap! (map-get? grid-nodes node-id) ERR_NODE_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get owner node)) ERR_NOT_AUTHORIZED)
    (asserts! (> storage-capacity u0) ERR_INVALID_AMOUNT)
    
    (map-set storage-systems node-id {
      owner: tx-sender,
      storage-capacity: storage-capacity,
      current-level: u0,
      charge-rate: charge-rate,
      discharge-rate: discharge-rate,
      battery-type: battery-type,
      efficiency: u950, ;; 95% efficiency
      incentives-earned: u0,
      last-updated: stacks-block-height
    })
    
    ;; Update total storage capacity
    (var-set total-storage-capacity (+ (var-get total-storage-capacity) storage-capacity))
    
    (ok true)
  )
)

;; Update node energy production/consumption
(define-public (update-node-status (node-id uint) (new-load uint))
  (let ((node (unwrap! (map-get? grid-nodes node-id) ERR_NODE_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get owner node)) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-load (get capacity node)) ERR_INSUFFICIENT_CAPACITY)
    
    ;; Update node data
    (map-set grid-nodes node-id
      (merge node { current-load: new-load })
    )
    
    ;; Update grid totals
    (let (
      (old-load (get current-load node))
      (current-total (var-get current-demand))
    )
      (var-set current-demand (+ (- current-total old-load) new-load))
    )
    
    ;; Update grid status and efficiency
    (update-grid-status)
    (var-set grid-efficiency-score (calculate-grid-efficiency))
    
    (ok true)
  )
)

;; Store energy in storage system (with incentives)
(define-public (store-energy (node-id uint) (energy-amount uint))
  (let (
    (storage (unwrap! (map-get? storage-systems node-id) ERR_NODE_NOT_FOUND))
    (incentive-amount (calculate-storage-incentive energy-amount))
  )
    (asserts! (is-eq tx-sender (get owner storage)) ERR_NOT_AUTHORIZED)
    (asserts! (<= (+ (get current-level storage) energy-amount) 
                  (get storage-capacity storage)) ERR_STORAGE_FULL)
    
    ;; Update storage level
    (map-set storage-systems node-id
      (merge storage {
        current-level: (+ (get current-level storage) energy-amount),
        incentives-earned: (+ (get incentives-earned storage) incentive-amount),
        last-updated: stacks-block-height
      })
    )
    
    ;; Update global storage level
    (var-set current-storage-level 
      (+ (var-get current-storage-level) energy-amount))
    
    (ok incentive-amount)
  )
)

;; Release energy from storage
(define-public (release-energy (node-id uint) (energy-amount uint))
  (let ((storage (unwrap! (map-get? storage-systems node-id) ERR_NODE_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get owner storage)) ERR_NOT_AUTHORIZED)
    (asserts! (>= (get current-level storage) energy-amount) ERR_INSUFFICIENT_STORAGE)
    
    ;; Update storage level
    (map-set storage-systems node-id
      (merge storage {
        current-level: (- (get current-level storage) energy-amount),
        last-updated: stacks-block-height
      })
    )
    
    ;; Update global storage level
    (var-set current-storage-level 
      (- (var-get current-storage-level) energy-amount))
    
    ;; Add to grid supply
    (var-set current-supply (+ (var-get current-supply) energy-amount))
    
    (ok true)
  )
)

;; Trigger emergency distribution protocol
(define-public (trigger-emergency-protocol (protocol-id uint))
  (let ((protocol (unwrap! (map-get? emergency-protocols protocol-id) ERR_INVALID_NODE)))
    (asserts! (check-emergency-conditions) ERR_EMERGENCY_ACTIVE)
    
    ;; Activate emergency mode
    (var-set emergency-active true)
    (var-set grid-status GRID_STATUS_EMERGENCY)
    
    ;; Redistribute power based on priority
    (redistribute-emergency-power protocol-id)
    
    (ok true)
  )
)

;; Redistribute power during emergency (simplified)
(define-private (redistribute-emergency-power (protocol-id uint))
  (begin
    ;; This would contain complex logic to redistribute power
    ;; based on priority levels and available resources
    ;; For now, we'll update the grid status
    (var-set emergency-active true)
    true
  )
)

;; Register utility company for grid integration
(define-public (register-utility-partner 
  (company-name (string-ascii 50))
  (connection-capacity uint))
  (begin
    (asserts! (> connection-capacity u0) ERR_INVALID_AMOUNT)
    
    (map-set utility-partners tx-sender {
      company-name: company-name,
      grid-connection-capacity: connection-capacity,
      is-authorized: true,
      cooperation-score: u500, ;; Start with medium score
      last-sync: stacks-block-height,
      emergency-contact: true
    })
    
    (ok true)
  )
)

;; Perform automated load balancing
(define-public (perform-load-balancing)
  (let (
    (current-efficiency (var-get grid-efficiency-score))
    (load-pct (calculate-load-percentage))
  )
    (if (< current-efficiency u800) ;; If efficiency below 80%
      (begin
        ;; Trigger load balancing procedures
        (var-set grid-efficiency-score (+ current-efficiency u50))
        (update-grid-status)
        (ok true)
      )
      (ok false) ;; No balancing needed
    )
  )
)

;; Update demand forecast
(define-public (update-demand-forecast 
  (time-period uint)
  (predicted-demand uint)
  (confidence-level uint)
  (weather-factor uint))
  (begin
    (asserts! (<= time-period u24) ERR_INVALID_AMOUNT) ;; 24 hours max
    (asserts! (<= confidence-level u100) ERR_INVALID_AMOUNT)
    
    (map-set demand-forecast time-period {
      historical-average: (var-get current-demand),
      predicted-demand: predicted-demand,
      confidence-level: confidence-level,
      weather-factor: weather-factor,
      seasonal-adjustment: u100 ;; Default no adjustment
    })
    
    ;; Update peak demand forecast
    (if (> predicted-demand (var-get peak-demand-forecast))
      (var-set peak-demand-forecast predicted-demand)
      true
    )
    
    (ok true)
  )
)

;; Record performance metrics
(define-public (record-performance-metrics)
  (let ((current-block stacks-block-height))
    (map-set performance-metrics current-block {
      total-demand: (var-get current-demand),
      total-supply: (var-get current-supply),
      grid-efficiency: (var-get grid-efficiency-score),
      renewable-percentage: u0, ;; Would be calculated from node data
      storage-utilization: (if (> (var-get total-storage-capacity) u0)
                            (/ (* (var-get current-storage-level) u100)
                               (var-get total-storage-capacity))
                            u0),
      emergency-events: (if (var-get emergency-active) u1 u0),
      cost-savings: u0 ;; Would be calculated based on efficiency gains
    })
    
    (ok current-block)
  )
)

;; Read-only functions

(define-read-only (get-grid-node (node-id uint))
  (map-get? grid-nodes node-id)
)

(define-read-only (get-storage-system (node-id uint))
  (map-get? storage-systems node-id)
)

(define-read-only (get-grid-status)
  {
    total-capacity: (var-get total-grid-capacity),
    current-demand: (var-get current-demand),
    current-supply: (var-get current-supply),
    grid-status: (var-get grid-status),
    emergency-active: (var-get emergency-active),
    efficiency-score: (var-get grid-efficiency-score),
    storage-level: (var-get current-storage-level),
    storage-capacity: (var-get total-storage-capacity)
  }
)

(define-read-only (get-load-percentage)
  (calculate-load-percentage)
)

(define-read-only (get-demand-forecast (time-period uint))
  (map-get? demand-forecast time-period)
)

(define-read-only (get-utility-partner (partner principal))
  (map-get? utility-partners partner)
)

(define-read-only (get-performance-metrics (target-block uint))
  (map-get? performance-metrics target-block)
)

(define-read-only (is-emergency-active)
  (var-get emergency-active)
)

(define-read-only (get-storage-incentive-preview (energy-amount uint))
  (calculate-storage-incentive energy-amount)
)
