## Summary

This PR introduces the vault-vault smart contract, a comprehensive solution for secure asset management with privacy-preserving features. The contract provides time-locked vault functionality, beneficiary management, and verifiable operations with a focus on low-friction user experience.

## Changes

### New Contract: vault-vault.clar (360+ lines)

**Core Features:**
- **Vault Creation**: Create time-locked vaults with designated beneficiaries
- **Secure Deposits**: Safe asset deposits with privacy considerations
- **Time-Locked Withdrawals**: Beneficiary withdrawals only after unlock height
- **Emergency Controls**: Owner emergency withdrawal capability
- **Vault Management**: Extend locks, close vaults, and manage approvals
- **History Tracking**: Complete audit trail of all vault operations
- **Multi-User Support**: Track up to 100 vaults per user

**Key Functions:**

*Public Functions:*
- `create-vault`: Create new vault with beneficiary, unlock height, and metadata
- `deposit`: Deposit STX into vault (owner or beneficiary)
- `withdraw`: Withdraw funds after unlock (beneficiary only)
- `emergency-withdraw`: Owner emergency withdrawal (closes vault)
- `extend-lock`: Extend vault unlock height
- `close-vault`: Deactivate empty vault
- `approve-withdrawal`: Grant withdrawal approval
- `revoke-approval`: Revoke withdrawal approval
- `toggle-emergency-pause`: System-wide emergency pause
- `transfer-admin`: Transfer administrative control

*Read-Only Functions:*
- `get-vault`: Retrieve complete vault data
- `get-vault-metadata`: Get vault name and description
- `get-vault-balance`: Check vault balance
- `get-user-vaults`: List all vaults for a user
- `is-vault-unlocked`: Check if vault is unlocked
- `get-vault-history`: Query vault operation history
- `has-approval`: Check withdrawal approval status
- `get-total-vaults`: Total number of vaults created
- `get-total-deposits`: Aggregate deposits across all vaults
- `get-admin`: View contract administrator
- `is-paused`: Check emergency pause status

**Security Features:**
- Minimum lock period enforcement (144 blocks ~ 24 hours)
- Time-lock validation preventing premature withdrawals
- Owner and beneficiary access controls
- Emergency pause capability
- Balance verification on all operations
- Secure STX transfer using as-contract
- Vault activity status tracking

**Data Structures:**
- `vaults`: Core vault data including owner, beneficiary, balance, unlock height
- `user-vaults`: User-to-vault mapping (max 100 vaults per user)
- `vault-metadata`: Custom names and descriptions
- `vault-history`: Operation audit trail
- `vault-approvals`: Multi-signature approval tracking

## Technical Details

**Contract Size:** 360+ lines of Clarity code

**Constants Defined:**
- Error codes: ERR-NOT-AUTHORIZED (u100), ERR-VAULT-NOT-FOUND (u101), ERR-INSUFFICIENT-BALANCE (u102), etc.
- MIN-LOCK-PERIOD: 144 blocks (~24 hours)

**State Variables:**
- `contract-admin`: Contract administrator principal
- `total-vaults`: Counter for created vaults
- `total-deposits`: Aggregate deposit tracking
- `emergency-pause`: System pause state

**Vault Properties:**
- Owner: Vault creator with full control
- Beneficiary: Designated recipient after unlock
- Balance: Current STX held in vault
- Unlock height: Block height when withdrawals become available
- Created at: Vault creation block
- Active: Vault operational status
- Total deposited: Lifetime deposits
- Total withdrawn: Lifetime withdrawals

## Testing

Contract validated with `clarinet check` - all syntax checks passed with minor warnings for unchecked data (acceptable for user inputs).

## Use Cases

1. **Inheritance/Estate Planning**: Time-locked asset distribution to beneficiaries
2. **Savings Vaults**: Forced savings with withdrawal restrictions
3. **Escrow Services**: Secure holding pending condition fulfillment
4. **Gift Vesting**: Gradual asset release over time
5. **Emergency Funds**: Protected reserves with controlled access

## Benefits

1. **Privacy-Focused**: Minimal data exposure while maintaining verifiability
2. **User Friendly**: Simple create-deposit-withdraw flow
3. **Secure by Design**: Multiple validation layers and access controls
4. **Transparent**: Full on-chain audit trail
5. **Flexible**: Extensible lock periods and metadata support
6. **Recoverable**: Emergency withdrawal for vault owners

## Security Considerations

- Time-locks cannot be shortened, only extended
- Beneficiary withdrawals only possible after unlock height
- Owner emergency withdrawal closes vault permanently
- All transfers validated for sufficient balance
- Emergency pause prevents new operations during incidents

## Future Enhancements

- Partial withdrawal support
- Recurring deposit schedules
- Multiple beneficiaries with allocation percentages
- Conditional release based on oracle data
- Integration with DeFi protocols for yield generation
- NFT/FT asset support beyond STX
