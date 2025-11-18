# CLAUDE.md - AI Assistant Guide for ReversalPRO

## Project Overview

**ReversalAIPROEA** is a MetaTrader 4 (MT4) Expert Advisor (automated trading bot) implementing dual trading strategies. Version 2.10 features a DCA Grid strategy and a simple No DCA + Stop Loss strategy.

**Key Facts:**
- Language: MQ4 (MetaQuotes Language 4) - similar to C
- Platform: MetaTrader 4 (Windows)
- Purpose: Automated forex/CFD trading
- Version: 2.10 - DUAL STRATEGY

## Repository Structure

```
ReversalPRO/
├── CLAUDE.md                    # This file
└── ReversalAIPROEA.mq4         # Main EA source (2,904 lines)
```

## Quick Reference

### File Sections (ReversalAIPROEA.mq4)

| Lines | Section | Purpose |
|-------|---------|---------|
| 1-70 | Header & Input Parameters | Version info, user-configurable settings |
| 71-152 | Global Variables & Cache | Runtime state, CacheData struct |
| 157-476 | EA Lifecycle | OnInit, OnDeinit, OnTick, OnChartEvent |
| 523-730 | Order Management | OpenBuyOrder, OpenSellOrder functions |
| 733-796 | DCA Logic | CheckForDCA implementation |
| 799-870 | Position Analysis | CountOrders, profit calculations |
| 873-986 | Auto Trade Signals | BB/RSI technical analysis |
| 989-1567 | Position Management | TP, SL, drawdown management |
| 1782-2569 | Trading Panel UI | Interactive chart panel |
| 2734-2849 | Persistence | Save/load settings and counters |
| 2855-2902 | Utilities | Cleanup and helper functions |

## Trading Strategies

### Strategy 1: DCA Grid (Default)
- Dollar Cost Averaging with grid-based position adding
- Multiple positions allowed (up to 10 per direction)
- Lot multiplier (1.5x) for averaging down
- TP Reduction after 6+ positions
- Drawdown Reducer closes pairs at threshold

**Key Parameters:**
- `S1_InitialTPPoints`: 500 (take profit)
- `S1_InitialDCADistance`: 200 (grid spacing)
- `S1_InitialMultiplier`: 1.5 (lot multiplier)
- `S1_MaxDCALevels`: 10 (max positions)

### Strategy 2: No DCA + SL
- Simple single position with fixed stop loss
- Max 1 Buy + 1 Sell at a time
- No DCA, no TP reduction, no drawdown reducer

**Key Parameters:**
- `S2_TPPoints`: 750 (take profit)
- `S2_SLPoints`: 600 (stop loss)

## Code Conventions

### Naming
- Global variables: `PascalCase` (e.g., `NextBuyLevel`, `TPPoints`)
- Local variables: `camelCase` or `snake_case`
- Constants/Enums: `UPPERCASE` (e.g., `STRATEGY_DCA_GRID`)
- UI Objects: Prefix with purpose (e.g., `"BuyButton"`, `"SellButton"`)

### Function Headers
```mq4
//+------------------------------------------------------------------+
//| Function Purpose Description                                      |
//+------------------------------------------------------------------+
void FunctionName()
{
```

### Strategy Branching Pattern
```mq4
if(CurrentStrategy == STRATEGY_DCA_GRID)
{
    // DCA grid logic
}
else if(CurrentStrategy == STRATEGY_NO_DCA_SL)
{
    // Simple buy/sell logic
}
```

### Persistence Pattern
```mq4
// Save
GlobalVariableSet("EA_LotSize", LotSize);

// Load
if(GlobalVariableCheck("EA_LotSize"))
    LotSize = GlobalVariableGet("EA_LotSize");
```

## Key Data Structures

### CacheData Struct (lines 120-135)
Performance optimization cache for order counts and calculations:
```mq4
struct CacheData {
   int buy_count, sell_count, total_positions;
   double total_profit, buy_profit, sell_profit;
   double buy_avg_price, sell_avg_price;
   double buy_total_lots, sell_total_lots;
   datetime last_update;
   bool needs_update;
};
```

### STRATEGY_TYPE Enum (lines 10-18)
```mq4
enum STRATEGY_TYPE {
   STRATEGY_DCA_GRID = 1,    // Strategy 1: DCA Grid
   STRATEGY_NO_DCA_SL = 2    // Strategy 2: No DCA + SL
};
```

## Important Functions

### Core MT4 Lifecycle
- `OnInit()` - Initialize EA, create panel, load settings
- `OnDeinit()` - Cleanup objects, save settings
- `OnTick()` - Main loop, runs on every price tick
- `OnChartEvent()` - Handle UI events (button clicks, dragging)

### Order Management
- `OpenBuyOrder()` / `OpenSellOrder()` - Place market orders
- `CheckForDCA(int order_type)` - Check if DCA conditions met
- `CloseAllBuyOrders()` / `CloseAllSellOrders()` - Close positions
- `EmergencyCloseAll()` - Close all immediately

### Analysis Functions
- `CountOrders(int order_type)` - Count buy/sell orders
- `GetTotalProfit()` / `GetProfitByType()` - Calculate profits
- `CalculateAveragePrice()` - Average entry price
- `CheckAutoTradeSignals()` - BB/RSI signal analysis
- `CheckDrawdownReducer()` - Drawdown management logic

### UI Functions
- `CreateTradingPanel()` - Build interactive panel
- `UpdatePanel()` - Refresh panel display
- `HandleButtonClick()` - Process button events

## Development Guidelines

### Making Changes

1. **Modifying Parameters**: Edit `input` variables at top of file (lines 20-70)
2. **Strategy Logic**: Focus on `OnTick()` and `ManagePositions()`
3. **UI Changes**: Work in `CreateTradingPanel()` and `UpdatePanel()`
4. **Adding Indicators**: See `CheckAutoTradeSignals()` for examples

### Testing

- Use MT4 Strategy Tester for backtesting
- Code checks `IsTesting()` and `IsOptimization()` for test mode
- No automated unit tests - manual testing required

### Deployment

1. Copy `.mq4` file to MT4 `Experts` folder
2. Compile in MetaEditor (F7)
3. Attach compiled `.ex4` to chart
4. Configure input parameters

## Common Tasks

### Add a New Input Parameter
```mq4
// Add after line ~70 in input parameters section
input double NewParam = 100.0;  // Description of parameter
```

### Add a New Function
```mq4
//+------------------------------------------------------------------+
//| Function Description                                              |
//+------------------------------------------------------------------+
void NewFunction()
{
    // Implementation
}
```

### Modify Order Logic
- Buy orders: `OpenBuyOrder()` (line ~523)
- Sell orders: `OpenSellOrder()` (line ~627)
- DCA logic: `CheckForDCA()` (line ~733)

### Add UI Element
See `CreateTradingPanel()` (line ~1782) for examples:
```mq4
CreateButton("ButtonName", "Label", x, y, width, height, clrBackground);
```

## Technical Indicators Used

- **Bollinger Bands**: `iBands()` - Period 20, Deviation 2.0
- **RSI**: `iRSI()` - Period 14

## Safety Features

- Duplicate order prevention (time/price checks)
- Lot size normalization
- Magic number verification
- Max position limits
- Drawdown monitoring

## Logging

Uses `Print()` for MT4 Journal output:
```mq4
Print("Message here");  // Outputs to Experts tab
```

Debug mode for Drawdown Reducer: `DDReducerDebug` parameter

## Important Notes for AI Assistants

### Do's
- Maintain the dual-strategy branching pattern
- Preserve cache invalidation calls when modifying trade logic
- Keep all `input` parameters at the top of the file
- Follow the existing function header comment style
- Test changes in Strategy Tester before live use

### Don'ts
- Don't remove safety checks (lot normalization, max levels)
- Don't change the MagicNumber without user consent
- Don't modify persistence keys (breaks saved settings)
- Don't add external dependencies (MT4 built-in only)

### Risk Warnings
- This is a trading system - changes can cause financial loss
- Always test thoroughly before live deployment
- DCA strategies can accumulate large positions
- Drawdown reducer closures may realize losses

## Version History

- v2.10 - DUAL STRATEGY: Current version with two strategy modes
- Previous versions: Single strategy DCA implementation

## Build Commands

No build commands - MQ4 files are compiled by MetaTrader 4:
1. Open in MetaEditor
2. Press F7 or click Compile
3. Results appear in Errors tab

## Dependencies

None - uses only MT4 built-in functions and indicators.

## Contact

Copyright: Reversal AI PRO EA
