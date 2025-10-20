# Redamancy - Basket Trading Protocol

A sophisticated DeFi protocol on the Stacks blockchain that enables creation, management, and trading of tokenized multi-asset baskets. Think of it as creating your own ETFs or index funds on-chain.

## Overview

Redamancy introduces a novel approach to portfolio management by allowing users to create custom asset baskets with configurable weights, automated rebalancing, and performance-based fee structures. Each basket is represented by tradeable tokens that track the underlying asset portfolio's value.

## Core Concepts

### Baskets
A basket is a collection of up to 10 different assets with specific weight allocations. Each basket has:
- Unique identifier and metadata (name, symbol)
- Creator/manager who controls rebalancing
- Configurable management fees (up to 5% annually)
- Public or private access settings
- Minimum investment thresholds

### Basket Tokens
When users deposit into a basket, they receive basket tokens representing their proportional ownership. These tokens:
- Can be transferred to other users
- Are redeemable for the underlying assets
- Accrue management fees over time
- Track performance through Net Asset Value (NAV)

### Net Asset Value (NAV)
The total value of all assets in a basket, used to calculate:
- Share price for new deposits
- Redemption value for withdrawals
- Performance metrics and high-water marks

## Key Features

### 1. Basket Creation

Create custom asset portfolios with precise control over composition:

```clarity
(create-basket 
    "DeFi Index"           ;; Basket name
    "DEFI"                 ;; Symbol
    (list 
        {asset-contract: 'SP..., weight: u5000}   ;; 50%
        {asset-contract: 'SP..., weight: u3000}   ;; 30%
        {asset-contract: 'SP..., weight: u2000}   ;; 20%
    )
    true                   ;; Public basket
    u200                   ;; 2% annual management fee
    u1000000               ;; Minimum investment (1 STX)
)
```

**Weight Requirements:**
- Must sum to exactly 10,000 (representing 100%)
- Each weight in basis points (1 bp = 0.01%)
- No duplicate assets allowed

### 2. Deposits

Invest in a basket and receive proportional shares:

```clarity
(deposit-to-basket 
    u1                     ;; Basket ID
    u10000000              ;; Amount (10 STX)
    u9500000               ;; Minimum shares (slippage protection)
)
```

**Deposit Mechanics:**
- Protocol fee: 0.5% of deposit amount
- Share calculation based on current NAV
- Initial deposits receive 1:1 share ratio
- Subsequent deposits priced at current NAV per share

### 3. Withdrawals

Redeem basket tokens for underlying value:

```clarity
(withdraw-from-basket 
    u1                     ;; Basket ID
    u5000000               ;; Shares to redeem
    u4800000               ;; Minimum value (slippage protection)
)
```

**Withdrawal Process:**
- Management fees deducted automatically
- Net value transferred to user
- 6-block minimum holding period enforced
- Performance tracking updated

### 4. Rebalancing

Basket creators can rebalance portfolios to maintain target weights:

```clarity
(rebalance-basket u1)      ;; Basket ID
```

**Rebalancing Rules:**
- Only basket creator can rebalance
- Minimum 144 blocks (~1 day) between rebalances
- Updates NAV and high-water mark
- Triggers performance fee calculations

### 5. Token Transfers

Basket tokens are fully transferable:

```clarity
;; Direct transfer
(transfer-basket-tokens 
    u1                     ;; Basket ID
    u1000000               ;; Amount
    tx-sender              ;; From
    'SP...                 ;; To
)

;; Approve spending
(approve-basket-tokens 
    u1                     ;; Basket ID
    'SP...                 ;; Spender
    u5000000               ;; Amount
)
```

## Fee Structure

### Protocol Fees
- **Deposit Fee:** 0.5% (50 basis points)
- Collected on all deposits
- Accumulated for protocol treasury
- Withdrawable by protocol owner

### Management Fees
- **Configurable:** 0% to 5% annually
- Set by basket creator
- Calculated based on time elapsed
- Deducted during withdrawals
- Paid to basket creator

### Performance Fees
- Tracked via high-water mark
- Enables performance-based compensation
- Transparent calculation methodology

## Smart Contract Functions

### Read-Only Functions

#### Get Basket Information
```clarity
(get-basket-info u1)
```
Returns basket metadata, supply, fees, and status.

#### Calculate NAV
```clarity
(calculate-basket-nav u1)
```
Computes total basket value across all assets.

#### Check Balance
```clarity
(get-basket-balance u1 'SP...)
```
Returns user's basket token balance.

#### Calculate Shares for Deposit
```clarity
(calculate-shares-for-deposit u1 u10000000)
```
Previews shares received for deposit amount.

#### Calculate Withdrawal Value
```clarity
(calculate-withdraw-value u1 u5000000)
```
Previews value received for share redemption.

#### Get Performance Metrics
```clarity
(get-basket-performance u1)
```
Returns NAV, high-water mark, and flow metrics.

#### Get User Investment
```clarity
(get-user-investment u1 'SP...)
```
Returns investment details and claim history.

#### Get Protocol Status
```clarity
(get-protocol-status)
```
Returns pause state, fees, and basket count.

### Public Functions

#### Administrative Functions

**Set Fee Recipient**
```clarity
(set-protocol-fee-recipient 'SP...)
```
Updates protocol fee destination (owner only).

**Toggle Pause**
```clarity
(toggle-protocol-pause)
```
Emergency pause/unpause mechanism (owner only).

**Withdraw Protocol Fees**
```clarity
(withdraw-protocol-fees)
```
Claims accumulated protocol fees (owner only).

**Close Basket**
```clarity
(close-basket u1)
```
Prevents new deposits (creator only).

## Security Features

### Access Control
- Creator-only functions for basket management
- Owner-only administrative controls
- Transfer approval system for delegated spending

### Attack Prevention
- Minimum 6-block holding period prevents flash loans
- Slippage protection on deposits and withdrawals
- Weight validation prevents manipulation
- Duplicate asset checking

### Emergency Controls
- Protocol-wide pause mechanism
- Individual basket closure capability
- Fee recipient updates for security

### Input Validation
- Zero amount rejection
- Balance sufficiency checks
- Weight sum validation (must equal 100%)
- Maximum asset count enforcement (10 assets)

## Use Cases

### Index Funds
Create broad market exposure baskets:
- Bitcoin DeFi index (top DeFi protocols)
- NFT project basket (leading collections)
- Stablecoin basket (diversified pegs)

### Thematic Investing
Target specific sectors or themes:
- Gaming tokens
- Metaverse assets
- Layer-2 solutions
- Governance tokens

### Risk Management
Build diversified portfolios:
- Conservative basket (80% stables, 20% growth)
- Balanced allocation
- Aggressive growth portfolio

### Social Trading
Follow successful traders:
- Copy basket allocations
- Track performance metrics
- Learn from top performers

### Automated Portfolios
Set-and-forget investing:
- Periodic rebalancing by creators
- Professional management
- Transparent fee structure

## Technical Architecture

### Data Structures

**Baskets Map**
- Stores basket metadata and configuration
- Tracks total supply and status
- Links to creator and fee settings

**Basket Assets Map**
- Maintains asset composition
- Tracks target weights and current amounts
- Supports up to 10 assets per basket

**Basket Balances Map**
- Records user token holdings
- Enables transfer functionality
- Supports allowance mechanism

**Performance Tracking Map**
- Stores NAV history
- Maintains high-water marks
- Aggregates deposit/withdrawal flows

**User Investments Map**
- Tracks individual positions
- Records entry timestamps
- Manages claim history

### Calculation Precision

All calculations use 6-decimal precision (PRECISION = 1,000,000):
- Accurate share pricing
- Fair fee calculations
- Minimal rounding errors
- Consistent NAV computation

### Gas Optimization

- Efficient data structures
- Minimal storage operations
- Optimized iteration patterns
- Batch operations where possible

## Constants Reference

```clarity
MAX_ASSETS_PER_BASKET:         10
PRECISION:                     1,000,000
MIN_REBALANCE_INTERVAL:        144 blocks (~1 day)
PROTOCOL_FEE_BPS:              50 (0.5%)
MAX_MANAGEMENT_FEE_BPS:        500 (5%)
```

## Integration Guide

### For Users

1. **Discover Baskets:** Query basket information using read-only functions
2. **Evaluate Performance:** Check NAV, high-water marks, and historical metrics
3. **Invest:** Deposit STX and receive basket tokens
4. **Monitor:** Track your position and accrued fees
5. **Exit:** Withdraw by redeeming basket tokens

### For Basket Creators

1. **Design Strategy:** Define asset allocation and fee structure
2. **Create Basket:** Call create-basket with configuration
3. **Manage:** Perform periodic rebalancing
4. **Earn Fees:** Collect management fees from withdrawals
5. **Grow:** Attract investors with strong performance

### For Integrators

1. **Query Functions:** Use read-only functions for data
2. **Price Feeds:** Calculate real-time share prices via NAV
3. **Analytics:** Track performance across multiple baskets
4. **Interfaces:** Build user-friendly basket management UIs
5. **Automation:** Create rebalancing bots or strategies

## Best Practices

### For Basket Creators

- Set competitive but fair management fees
- Rebalance regularly to maintain target weights
- Communicate strategy clearly in basket metadata
- Monitor market conditions and adjust as needed
- Build reputation through consistent performance

### For Investors

- Review basket composition before investing
- Understand fee structures completely
- Diversify across multiple baskets
- Monitor performance regularly
- Consider minimum holding periods

### For Developers

- Always check function return values
- Handle all possible error codes
- Implement slippage protection
- Cache read-only function results appropriately
- Test thoroughly before mainnet deployment

## Future Enhancements

Potential protocol upgrades:
- Multi-asset deposit/withdrawal support
- Automated rebalancing strategies
- Cross-basket atomic swaps
- Governance token integration
- Yield farming strategies
- Oracle price feeds for accurate NAV
- Advanced fee structures (performance fees)
- Basket-to-basket conversions
- Time-weighted returns calculation
- Social features and reputation systems

