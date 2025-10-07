# DeFi Liquidation Shield Protocol

## Overview

The DeFi Liquidation Shield Protocol is an automated risk management system designed to protect decentralized lending positions from liquidation events. Through real-time monitoring, predictive analytics, and emergency interventions, the protocol helps users maintain healthy collateral ratios during market volatility.

## Key Features

- **Automated Protection**: Real-time monitoring of collateral-to-debt ratios
- **Customizable Risk Parameters**: User-defined alert thresholds and intervention limits
- **Emergency Reserve System**: Community-funded pool for position rescues
- **Auto-topup Capability**: Automatic collateral additions when positions become risky
- **Liquidation Prevention**: Proactive interventions before liquidation thresholds are reached
- **Event Tracking**: Complete history of liquidations and interventions

## Protocol Parameters

- **Safe Collateral Ratio**: 150% (1500 basis points)
- **Liquidation Threshold**: 120% (1200 basis points)
- **Service Fee**: 1% (100 basis points) of collateral value
- **Maximum Rescue Amount**: 1,000,000,000,000 units

## Core Functionality

### Position Management

#### Add Collateral
```clarity
(add-collateral (amount uint))
```
Deposit collateral into your protected position. Increases your health ratio and protocol total protected value.

#### Remove Collateral
```clarity
(remove-collateral (amount uint))
```
Withdraw collateral from your position. The protocol ensures your remaining collateral maintains the safe collateral ratio (150%).

### Protection Services

#### Enable Protection
```clarity
(enable-protection)
```
Activate protection services for your position. Requires a one-time service fee of 1% of your collateral value, which is added to the emergency reserve fund.

#### Disable Protection
```clarity
(disable-protection)
```
Deactivate protection services. Your position will no longer be monitored or eligible for emergency interventions.

#### Configure Protection Settings
```clarity
(set-protection-settings 
  (auto-topup bool)
  (delegate (optional principal))
  (max-intervention uint)
  (alert-level uint))
```
Customize your protection preferences:
- **auto-topup**: Enable automatic collateral additions
- **delegate**: Optional address authorized to manage your position
- **max-intervention**: Maximum amount the protocol can add to your position
- **alert-level**: Health ratio threshold that triggers alerts (must be between 120% and 150%)

### Emergency Interventions

#### Rescue Position
```clarity
(rescue-position (user principal) (rescue-amount uint))
```
Execute emergency rescue for an at-risk position. Draws from the emergency reserve to add collateral and prevent liquidation. Can only be triggered when:
- Position has active protection
- Health ratio falls below the user's alert threshold
- Rescue amount is within the user's max intervention limit
- Emergency reserve has sufficient funds

## Read-Only Functions

### Get Position Data
```clarity
(get-position (user principal))
```
Returns complete position information including collateral, debt, protection status, and fees paid.

### Get Health Ratio
```clarity
(get-health-ratio (user principal))
```
Calculates the current collateral-to-debt ratio as a percentage (10000 = 100%).

### Check Risk Status
```clarity
(is-at-risk (user principal))
```
Determines if a position is below the liquidation threshold of 120%.

### Get Protection Settings
```clarity
(get-protection-settings (user principal))
```
Returns the user's current protection configuration.

### Get Protocol Statistics
```clarity
(get-protocol-stats)
```
Returns comprehensive protocol metrics including total protected value, emergency reserve balance, and liquidation count.

### Get Liquidation Record
```clarity
(get-liquidation-record (event-id uint))
```
Retrieves details of a specific liquidation event.

## Administrative Functions

The following functions are restricted to the contract owner:

### Update Debt
```clarity
(update-debt (user principal) (new-debt uint))
```
Synchronize debt amounts from external lending protocols.

### Record Liquidation
```clarity
(record-liquidation (user principal) (debt-amount uint) (collateral-seized uint))
```
Log liquidation events and update position states accordingly.

### Toggle Protocol State
```clarity
(toggle-protocol-state)
```
Pause or resume protocol operations for maintenance or emergencies.

### Withdraw Reserve
```clarity
(withdraw-reserve (amount uint))
```
Extract funds from the emergency reserve (admin only).

## Error Codes

- **u1001**: Unauthorized - caller lacks required permissions
- **u1002**: Insufficient funds - not enough balance for operation
- **u1003**: Position missing - no position exists for user
- **u1004**: Invalid value - parameter out of acceptable range
- **u1005**: Collateral too low - would violate safe collateral ratio
- **u1006**: Protection active - protection already enabled
- **u1007**: Protection inactive - protection not enabled
- **u1008**: Threshold out of range - alert level invalid
- **u1009**: Reserve depleted - emergency fund insufficient
- **u1010**: Protocol suspended - operations temporarily halted
- **u1011**: Invalid user - operation cannot target self
- **u1012**: Invalid contact - delegate address invalid

## Usage Example

### Basic Position Setup

1. Add collateral to create a position:
```clarity
(contract-call? .liquidation-shield add-collateral u100000000)
```

2. Enable protection:
```clarity
(contract-call? .liquidation-shield enable-protection)
```

3. Configure protection settings:
```clarity
(contract-call? .liquidation-shield set-protection-settings
  true                          ;; Enable auto-topup
  (some 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)  ;; Emergency delegate
  u50000000                     ;; Max intervention: 50M units
  u1300)                        ;; Alert at 130% health ratio
```

## Security Considerations

- Contract owner has privileged access to administrative functions
- Users should carefully set max intervention amounts to limit protocol control
- Emergency reserve funds are pooled from all protection fees
- Protocol can be paused by the owner in case of emergencies
- All STX transfers are validated and protected by Clarity's native safety features

## Integration Notes

This protocol is designed to integrate with external lending platforms. The administrator must regularly sync debt amounts using the `update-debt` function to ensure accurate health ratio calculations.