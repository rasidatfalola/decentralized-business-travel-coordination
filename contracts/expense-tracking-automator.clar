;; Expense Tracking Automator Contract
;; Automates business travel expense tracking, receipt verification,
;; approval processing, and reimbursement management

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u600))
(define-constant ERR_EXPENSE_EXISTS (err u601))
(define-constant ERR_EXPENSE_NOT_FOUND (err u602))
(define-constant ERR_INVALID_AMOUNT (err u603))
(define-constant ERR_INVALID_STATUS (err u604))
(define-constant ERR_RECEIPT_NOT_FOUND (err u605))
(define-constant ERR_INVALID_CATEGORY (err u606))
(define-constant ERR_REIMBURSEMENT_EXISTS (err u607))
(define-constant ERR_INSUFFICIENT_BALANCE (err u608))

;; Expense Status Constants
(define-constant STATUS_SUBMITTED u1)
(define-constant STATUS_UNDER_REVIEW u2)
(define-constant STATUS_APPROVED u3)
(define-constant STATUS_REJECTED u4)
(define-constant STATUS_REIMBURSED u5)

;; Expense Categories
(define-constant CATEGORY_FLIGHT u1)
(define-constant CATEGORY_HOTEL u2)
(define-constant CATEGORY_TRANSPORT u3)
(define-constant CATEGORY_MEALS u4)
(define-constant CATEGORY_ENTERTAINMENT u5)
(define-constant CATEGORY_COMMUNICATION u6)
(define-constant CATEGORY_MISCELLANEOUS u7)

;; Approval Levels
(define-constant APPROVAL_AUTO u1)
(define-constant APPROVAL_MANAGER u2)
(define-constant APPROVAL_FINANCE u3)
(define-constant APPROVAL_EXECUTIVE u4)

;; Data Maps and Variables
(define-map expense-reports
  { expense-id: (string-ascii 50) }
  {
    travel-request-id: (string-ascii 50),
    employee-id: (string-ascii 50),
    amount: uint,
    currency: (string-ascii 10),
    category: uint,
    description: (string-ascii 200),
    expense-date: uint,
    receipt-hash: (string-ascii 64),
    merchant: (string-ascii 100),
    location: (string-ascii 100),
    status: uint,
    approval-level: uint,
    approved-by: principal,
    approval-date: uint,
    rejection-reason: (string-ascii 200),
    submitted-by: principal,
    submitted-at: uint
  }
)

(define-map receipt-verification
  { receipt-id: (string-ascii 50) }
  {
    expense-id: (string-ascii 50),
    receipt-hash: (string-ascii 64),
    verification-status: uint,
    verification-date: uint,
    verification-method: (string-ascii 50),
    verified-by: principal,
    metadata: (string-ascii 300)
  }
)

(define-map reimbursement-requests
  { reimbursement-id: (string-ascii 50) }
  {
    employee-id: (string-ascii 50),
    total-amount: uint,
    expense-count: uint,
    expense-ids: (list 50 (string-ascii 50)),
    payment-method: (string-ascii 50),
    bank-details: (string-ascii 200),
    status: uint,
    processed-by: principal,
    processing-date: uint,
    payment-reference: (string-ascii 100)
  }
)

(define-map expense-categories
  { category-id: uint }
  {
    name: (string-ascii 50),
    max-amount: uint,
    requires-receipt: bool,
    auto-approval-threshold: uint,
    tax-deductible: bool,
    active: bool
  }
)

(define-map approval-workflow
  { workflow-id: (string-ascii 50) }
  {
    expense-id: (string-ascii 50),
    current-step: uint,
    total-steps: uint,
    approvers: (list 5 principal),
    approval-history: (list 5 { approver: principal, decision: uint, date: uint }),
    completed: bool,
    final-decision: uint
  }
)

(define-map expense-analytics
  { employee-id: (string-ascii 50), period: uint }
  {
    total-expenses: uint,
    total-amount: uint,
    approved-amount: uint,
    rejected-amount: uint,
    average-expense: uint,
    category-breakdown: (list 7 { category: uint, amount: uint }),
    compliance-score: uint
  }
)

(define-data-var next-reimbursement-id uint u1)
(define-data-var total-expenses uint u0)
(define-data-var total-approved-amount uint u0)
(define-data-var total-reimbursed-amount uint u0)

;; Private Functions
(define-private (is-authorized (user principal))
  (or (is-eq user CONTRACT_OWNER) (is-finance-approver user))
)

(define-private (is-finance-approver (user principal))
  ;; Simplified check - in real implementation would check finance role
  (is-eq user CONTRACT_OWNER)
)

(define-private (validate-status (status uint))
  (and (>= status STATUS_SUBMITTED) (<= status STATUS_REIMBURSED))
)

(define-private (validate-category (category uint))
  (and (>= category CATEGORY_FLIGHT) (<= category CATEGORY_MISCELLANEOUS))
)

(define-private (calculate-approval-level (amount uint) (category uint))
  (if (> amount u5000) APPROVAL_EXECUTIVE
  (if (> amount u1000) APPROVAL_FINANCE
  (if (> amount u500) APPROVAL_MANAGER
  APPROVAL_AUTO)))
)

(define-private (verify-receipt-hash (receipt-hash (string-ascii 64)))
  ;; Simplified verification - in real implementation would verify hash
  (> (len receipt-hash) u0)
)

(define-private (calculate-tax-impact (amount uint) (category uint))
  ;; Simplified tax calculation
  (if (is-tax-deductible category)
    (/ (* amount u20) u100) ;; 20% tax benefit
    u0
  )
)

(define-private (is-tax-deductible (category uint))
  (match (map-get? expense-categories { category-id: category })
    cat-data (get tax-deductible cat-data)
    false
  )
)

;; Public Functions

;; Submit expense report
(define-public (submit-expense
  (expense-id (string-ascii 50))
  (travel-request-id (string-ascii 50))
  (employee-id (string-ascii 50))
  (amount uint)
  (currency (string-ascii 10))
  (category uint)
  (description (string-ascii 200))
  (expense-date uint)
  (receipt-hash (string-ascii 64))
  (merchant (string-ascii 100))
  (location (string-ascii 100))
  )
  (begin
    (asserts! (is-none (map-get? expense-reports { expense-id: expense-id })) ERR_EXPENSE_EXISTS)
    (asserts! (validate-category category) ERR_INVALID_CATEGORY)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (verify-receipt-hash receipt-hash) ERR_RECEIPT_NOT_FOUND)
    
    (let (
      (approval-level (calculate-approval-level amount category))
    )
      (map-set expense-reports
        { expense-id: expense-id }
        {
          travel-request-id: travel-request-id,
          employee-id: employee-id,
          amount: amount,
          currency: currency,
          category: category,
          description: description,
          expense-date: expense-date,
          receipt-hash: receipt-hash,
          merchant: merchant,
          location: location,
          status: STATUS_SUBMITTED,
          approval-level: approval-level,
          approved-by: tx-sender,
          approval-date: u0,
          rejection-reason: "",
          submitted-by: tx-sender,
          submitted-at: stacks-block-height
        }
      )
      
      ;; Auto-approve small expenses
      (if (is-eq approval-level APPROVAL_AUTO)
        (unwrap-panic (approve-expense expense-id "Auto-approved"))
        true
      )
      
      (var-set total-expenses (+ (var-get total-expenses) u1))
      (ok expense-id)
    )
  )
)

;; Approve expense
(define-public (approve-expense
  (expense-id (string-ascii 50))
  (approval-notes (string-ascii 200))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? expense-reports { expense-id: expense-id })) ERR_EXPENSE_NOT_FOUND)
    
    (let (
      (expense (unwrap! (map-get? expense-reports { expense-id: expense-id }) ERR_EXPENSE_NOT_FOUND))
    )
      (asserts! (or (is-eq (get status expense) STATUS_SUBMITTED) 
                    (is-eq (get status expense) STATUS_UNDER_REVIEW)) ERR_INVALID_STATUS)
      
      (map-set expense-reports
        { expense-id: expense-id }
        (merge expense {
          status: STATUS_APPROVED,
          approved-by: tx-sender,
          approval-date: stacks-block-height
        })
      )
      
      (var-set total-approved-amount (+ (var-get total-approved-amount) (get amount expense)))
      (ok true)
    )
  )
)

;; Reject expense
(define-public (reject-expense
  (expense-id (string-ascii 50))
  (rejection-reason (string-ascii 200))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? expense-reports { expense-id: expense-id })) ERR_EXPENSE_NOT_FOUND)
    
    (let (
      (expense (unwrap! (map-get? expense-reports { expense-id: expense-id }) ERR_EXPENSE_NOT_FOUND))
    )
      (asserts! (or (is-eq (get status expense) STATUS_SUBMITTED) 
                    (is-eq (get status expense) STATUS_UNDER_REVIEW)) ERR_INVALID_STATUS)
      
      (map-set expense-reports
        { expense-id: expense-id }
        (merge expense {
          status: STATUS_REJECTED,
          rejection-reason: rejection-reason,
          approved-by: tx-sender,
          approval-date: stacks-block-height
        })
      )
      (ok true)
    )
  )
)

;; Verify receipt
(define-public (verify-receipt
  (receipt-id (string-ascii 50))
  (expense-id (string-ascii 50))
  (receipt-hash (string-ascii 64))
  (verification-method (string-ascii 50))
  (metadata (string-ascii 300))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? expense-reports { expense-id: expense-id })) ERR_EXPENSE_NOT_FOUND)
    
    (map-set receipt-verification
      { receipt-id: receipt-id }
      {
        expense-id: expense-id,
        receipt-hash: receipt-hash,
        verification-status: u1, ;; verified
        verification-date: stacks-block-height,
        verification-method: verification-method,
        verified-by: tx-sender,
        metadata: metadata
      }
    )
    (ok receipt-id)
  )
)

;; Create reimbursement request
(define-public (create-reimbursement-request
  (employee-id (string-ascii 50))
  (expense-ids (list 50 (string-ascii 50)))
  (payment-method (string-ascii 50))
  (bank-details (string-ascii 200))
  )
  (let (
    (reimbursement-id (uint-to-string (var-get next-reimbursement-id)))
    (total-amount (calculate-total-amount expense-ids))
    (expense-count (len expense-ids))
  )
    (asserts! (> total-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> expense-count u0) ERR_INVALID_AMOUNT)
    
    (map-set reimbursement-requests
      { reimbursement-id: reimbursement-id }
      {
        employee-id: employee-id,
        total-amount: total-amount,
        expense-count: expense-count,
        expense-ids: expense-ids,
        payment-method: payment-method,
        bank-details: bank-details,
        status: STATUS_SUBMITTED,
        processed-by: tx-sender,
        processing-date: u0,
        payment-reference: ""
      }
    )
    
    (var-set next-reimbursement-id (+ (var-get next-reimbursement-id) u1))
    (ok reimbursement-id)
  )
)

;; Process reimbursement
(define-public (process-reimbursement
  (reimbursement-id (string-ascii 50))
  (payment-reference (string-ascii 100))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? reimbursement-requests { reimbursement-id: reimbursement-id })) ERR_EXPENSE_NOT_FOUND)
    
    (let (
      (reimbursement (unwrap! (map-get? reimbursement-requests { reimbursement-id: reimbursement-id }) ERR_EXPENSE_NOT_FOUND))
    )
      (asserts! (is-eq (get status reimbursement) STATUS_SUBMITTED) ERR_INVALID_STATUS)
      
      (map-set reimbursement-requests
        { reimbursement-id: reimbursement-id }
        (merge reimbursement {
          status: STATUS_REIMBURSED,
          processed-by: tx-sender,
          processing-date: stacks-block-height,
          payment-reference: payment-reference
        })
      )
      
      ;; Update expense statuses to reimbursed
      (update-expenses-to-reimbursed (get expense-ids reimbursement))
      
      (var-set total-reimbursed-amount (+ (var-get total-reimbursed-amount) (get total-amount reimbursement)))
      (ok true)
    )
  )
)

;; Configure expense category
(define-public (configure-expense-category
  (category-id uint)
  (name (string-ascii 50))
  (max-amount uint)
  (requires-receipt bool)
  (auto-approval-threshold uint)
  (tax-deductible bool)
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (validate-category category-id) ERR_INVALID_CATEGORY)
    
    (map-set expense-categories
      { category-id: category-id }
      {
        name: name,
        max-amount: max-amount,
        requires-receipt: requires-receipt,
        auto-approval-threshold: auto-approval-threshold,
        tax-deductible: tax-deductible,
        active: true
      }
    )
    (ok category-id)
  )
)

;; Private helper functions
(define-private (calculate-total-amount (expense-ids (list 50 (string-ascii 50))))
  ;; Simplified calculation - would iterate through expenses in real implementation
  u1000 ;; Mock total
)

(define-private (update-expenses-to-reimbursed (expense-ids (list 50 (string-ascii 50))))
  ;; Would update each expense status to reimbursed in real implementation
  true
)

;; Read-only functions
(define-read-only (get-expense-report (expense-id (string-ascii 50)))
  (map-get? expense-reports { expense-id: expense-id })
)

(define-read-only (get-receipt-verification (receipt-id (string-ascii 50)))
  (map-get? receipt-verification { receipt-id: receipt-id })
)

(define-read-only (get-reimbursement-request (reimbursement-id (string-ascii 50)))
  (map-get? reimbursement-requests { reimbursement-id: reimbursement-id })
)

(define-read-only (get-expense-category (category-id uint))
  (map-get? expense-categories { category-id: category-id })
)

(define-read-only (get-expense-stats)
  (let (
    (total (var-get total-expenses))
    (approved-amount (var-get total-approved-amount))
    (reimbursed-amount (var-get total-reimbursed-amount))
  )
    {
      total-expenses: total,
      total-approved-amount: approved-amount,
      total-reimbursed-amount: reimbursed-amount,
      pending-reimbursement: (- approved-amount reimbursed-amount)
    }
  )
)

(define-read-only (calculate-expense-tax-benefit (expense-id (string-ascii 50)))
  (match (map-get? expense-reports { expense-id: expense-id })
    expense (some {
              tax-benefit: (calculate-tax-impact (get amount expense) (get category expense)),
              amount: (get amount expense),
              category: (get category expense)
            })
    none
  )
)

;; Helper function to convert int to string (simplified)
(define-private (uint-to-string (value uint))
  (if (is-eq value u0) "0"
  (if (is-eq value u1) "1"
  (if (is-eq value u2) "2"
  (if (is-eq value u3) "3"
  (if (is-eq value u4) "4"
  (if (is-eq value u5) "5"
  "6"))))))
)
