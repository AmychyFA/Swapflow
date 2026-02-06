# SwapFlow AMM

A decentralized Automated Market Maker built on Stacks with Bitcoin-level security.

## Overview

SwapFlow enables trustless token swaps through constant product liquidity markets (x × y = k). Create trading pairs, provide liquidity to earn fees, and swap tokens without intermediaries.

## Features

- **Bitcoin-Secured**: Leverages Stacks' Proof of Transfer consensus
- **0.3% Trading Fee**: Distributed to liquidity providers
- **Slippage Protection**: Built-in safeguards for all operations
- **Unlimited Markets**: Create any token pair combination

## Core Functions

### Market Management

**Create Market**
```clarity
(create-market (token-primary principal) (token-secondary principal) (amount-primary uint) (amount-secondary uint))
```
Initialize a new trading pair with initial liquidity.

**Provide Liquidity**
```clarity
(provide-liquidity (market-id uint) (amount-primary uint) (amount-secondary uint) (min-shares uint))
```
Add liquidity and receive position shares.

**Remove Liquidity**
```clarity
(remove-liquidity (market-id uint) (shares-to-burn uint) (min-primary uint) (min-secondary uint))
```
Withdraw liquidity by burning shares.

### Trading

**Swap Primary → Secondary**
```clarity
(execute-swap-primary (market-id uint) (amount-in uint) (min-amount-out uint))
```

**Swap Secondary → Primary**
```clarity
(execute-swap-secondary (market-id uint) (amount-in uint) (min-amount-out uint))
```

### Queries

**Get Market Info**
```clarity
(get-market-info (market-id uint))
```

**Preview Trade**
```clarity
(preview-trade (market-id uint) (token-in principal) (amount-input uint))
```

**Check Position**
```clarity
(get-position-size (market-id uint) (holder principal))
```

## Quick Start

### 1. Create a Market
```clarity
(contract-call? .swapflow-amm create-market 
  .token-a 
  .token-b 
  u1000000000  ;; 1000 token A
  u2000000000  ;; 2000 token B
)
```

### 2. Add Liquidity
```clarity
(contract-call? .swapflow-amm provide-liquidity 
  u0           ;; market-id
  u500000000   ;; 500 token A
  u1000000000  ;; 1000 token B
  u700000000   ;; min shares
)
```

### 3. Swap Tokens
```clarity
(contract-call? .swapflow-amm execute-swap-primary 
  u0          ;; market-id
  u100000000  ;; 100 token A
  u190000000  ;; min output
)
```

## Error Codes

| Code | Description |
|------|-------------|
| u300 | Access denied |
| u301 | Operation blocked |
| u302 | Reserves depleted |
| u303 | Invalid value |
| u304 | Slippage exceeded |
| u305 | Amount cannot be zero |
| u306 | Market already exists |
| u307 | Market not found |
| u308 | Insufficient balance |

## How It Works

### Pricing Formula
```
reserve-primary × reserve-secondary = k (constant)
```
When you trade, reserves adjust to maintain this constant, automatically setting prices.

### Position Shares
```
shares = sqrt(amount-primary × amount-secondary)
```
Your shares represent your % of the pool. Trading fees increase pool value, making your shares more valuable.

## Development

```bash
# Test contracts
clarinet test

# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Roadmap

- [x] Core AMM functionality
- [ ] Multi-hop routing
- [ ] TWAP oracles
- [ ] Concentrated liquidity
- [ ] Governance token
