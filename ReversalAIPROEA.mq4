//+------------------------------------------------------------------+
//|                                  ReversalAIPROEA.mq4            |
//|                                     Version 2.10 - DUAL STRATEGY |
//|           Strategy 1: DCA Grid | Strategy 2: No DCA + SL        |
//+------------------------------------------------------------------+
#property copyright "Reversal AI PRO EA"
#property version   "2.10"
#property strict

// Strategy Selection Enum
enum STRATEGY_TYPE
{
   STRATEGY_DCA_GRID = 1,     // Strategy 1: DCA Grid (Original)
   STRATEGY_NO_DCA_SL = 2     // Strategy 2: No DCA + SL
};

// Strategy Selection Parameter (MUST BE FIRST)
input STRATEGY_TYPE StrategyType = STRATEGY_DCA_GRID;  // Trading Strategy Selection

// Common Parameters
input double InitialLotSize = 0.01;
input int MagicNumber = 12345;

// === STRATEGY 1: DCA GRID PARAMETERS (Original) ===
input string S1_SEPARATOR = "===== STRATEGY 1: DCA GRID =====";  // Strategy 1 Settings
input double S1_InitialTPPoints = 500;      // S1: Take Profit in points
input double S1_InitialDCADistance = 200;   // S1: DCA distance in points
input double S1_InitialMultiplier = 1.5;    // S1: Lot multiplier for DCA
input int S1_MaxDCALevels = 10;             // S1: Maximum DCA levels
input int S1_MaxTotalPositions = 10;        // S1: Maximum total positions

// TP Reduction Parameters (Strategy 1 Only)
input bool S1_EnableTPReduction = true;     // S1: Enable TP Reduction
input int S1_TPReductionLevel = 6;          // S1: Position count to trigger TP reduction
input double S1_ReducedTPPoints = 100;      // S1: Reduced TP in points when triggered

// DD Reducer Parameters (Strategy 1 Only)
input bool S1_EnableDrawdownReducer = true; // S1: Enable drawdown reducer
input double S1_DDPercentage = 10.0;        // S1: Percentage threshold for DD reducer
input int S1_CloseOrderLevel = 7;           // S1: Minimum positions for DD Reducer activation

// === STRATEGY 2: NO DCA + SL PARAMETERS (New) ===
input string S2_SEPARATOR = "===== STRATEGY 2: NO DCA + SL =====";  // Strategy 2 Settings
input double S2_TPPoints = 750;             // S2: Take Profit in points
input double S2_SLPoints = 600;             // S2: Stop Loss in points
input double S2_LossMultiplier = 2.0;       // S2: Lot multiplier after SL hit
input int S2_MaxMultiplierLevel = 5;        // S2: Max consecutive multiplications

// === COMMON PARAMETERS ===
input string COMMON_SEPARATOR = "===== COMMON PARAMETERS =====";  // Common Settings
input bool DDReducerDebug = true;           // Enable DD Reducer debug output

// Money Management Parameters
input bool EnableMoneyManagement = true;  // Enable Money Management
input double BalancePerLot = 1000.0;      // Account Balance per 0.01 lot

// Auto Trade Parameters
input bool EnableAutoTrade = false;       // Enable Auto Trade
input int BBPeriod = 20;                  // Bollinger Band Period
input double BBDeviation = 2.0;           // Bollinger Band Deviation
input int RSIPeriod = 14;                 // RSI Period
input double RSIOverbought = 70.0;        // RSI Overbought Level
input double RSIOversold = 30.0;          // RSI Oversold Level
input int CheckIntervalSeconds = 5;       // Check Interval in Seconds

// Visual Parameters
input color BuyColor = clrBlue;
input color SellColor = clrRed;
input color TPColor = clrGreen;
input color SLColor = clrRed;  // Added for Strategy 2
input color BEColor = clrYellow;

// Global Variables
STRATEGY_TYPE CurrentStrategy;  // Current active strategy
bool BuyPaused = false;
bool SellPaused = false;
double CurrentTPLevel = 0;
double CurrentSLLevel = 0;
bool PanelVisible = true;
bool PanelMinimized = false;
bool DarkTheme = false;
int TotalTradesCount = 0;
double MaxDrawdown = 0;
double PeakBalance = 0;
datetime LastBuyOrderTime = 0;
datetime LastSellOrderTime = 0;
double LastBuyOrderPrice = 0;
double LastSellOrderPrice = 0;
datetime LastAutoTradeCheck = 0;

// Runtime Variables (can be modified)
double LotSize = 0.01;
double TPPoints = 500;
double SLPoints = 0;  // Added for Strategy 2
double DCADistance = 200;
double Multiplier = 1.5;
int MaxDCALevels = 10;  // Will be set based on strategy
int MaxTotalPositions = 10;  // Will be set based on strategy
bool DrawdownReducerEnabled = true;
double DDPercentThreshold = 10.0;
int TargetOrderLevel = 1;
bool AutoTradeEnabled = false;
bool MoneyManagementEnabled = false;
bool TPReductionEnabled = true;
int TPReductionPositions = 6;
double ReducedTP = 100;

// Strategy 2: Consecutive Loss Tracking for Martingale
int S2_BuyConsecutiveLosses = 0;    // Consecutive SL hits on buy orders
int S2_SellConsecutiveLosses = 0;   // Consecutive SL hits on sell orders
int S2_LastBuyTicket = 0;           // Last buy order ticket
int S2_LastSellTicket = 0;          // Last sell order ticket

// Persistent Level Counters - NEVER RESET
int NextBuyLevel = 1;   // Next level number for buy orders
int NextSellLevel = 1;  // Next level number for sell orders

// Panel position and size
int PanelX = 20;
int PanelY = 30;
int PanelWidth = 300;  
int PanelHeight = 920;  // Increased for new elements

// Panel Objects Array
string PanelObjects[120];

// OPTIMIZATION: Cache variables to reduce calculations
struct CacheData
{
   int buy_count;
   int sell_count;
   int total_positions;
   double total_profit;
   double buy_profit;
   double sell_profit;
   double buy_avg_price;
   double sell_avg_price;
   double buy_total_lots;
   double sell_total_lots;
   datetime last_update;
   bool needs_update;
};
CacheData cache;

// OPTIMIZATION: Track what needs updating
bool panel_needs_full_refresh = true;
bool panel_data_changed = false;
datetime last_panel_update = 0;
int update_frequency = 1; // Update every N ticks

// OPTIMIZATION: String cache for formatted values
string cached_total_profit_str = "";
string cached_buy_profit_str = "";
string cached_sell_profit_str = "";
string cached_info_str = "";
double last_total_profit = -999999;
double last_buy_profit = -999999;
double last_sell_profit = -999999;
int last_buy_count = -1;
int last_sell_count = -1;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize strategy
   CurrentStrategy = StrategyType;
   
   // Skip loading saved values when in Strategy Tester
   if(!IsTesting() && !IsOptimization())
   {
      // Load saved settings only in live/demo trading
      LoadPanelSettings();
      LoadRuntimeValues();
   }
   
   // Initialize runtime variables based on selected strategy
   InitializeStrategyParameters();
   
   // Validate lot size
   double min_lot = MarketInfo(Symbol(), MODE_MINLOT);
   double max_lot = MarketInfo(Symbol(), MODE_MAXLOT);
   double lot_step = MarketInfo(Symbol(), MODE_LOTSTEP);
   
   if(LotSize < min_lot)
   {
      LotSize = min_lot;
      Print("Warning: Lot size adjusted to minimum: ", LotSize);
   }
   
   if(LotSize > max_lot)
   {
      LotSize = max_lot;
      Print("Warning: Lot size adjusted to maximum: ", LotSize);
   }
   
   // Initialize peak balance for drawdown calculation
   PeakBalance = AccountBalance();
   
   // OPTIMIZATION: Initialize cache
   InitializeCache();
   
   // Initialize panel objects array
   InitializePanelObjects();
   
   CreateTradingPanel();
   
   // Print initialization info
   Print("=== EA INITIALIZED v2.10 - DUAL STRATEGY ===");
   Print("ACTIVE STRATEGY: ", GetStrategyName());
   
   if(CurrentStrategy == STRATEGY_DCA_GRID)
   {
      Print("Strategy 1: DCA Grid Mode");
      Print("Max DCA Levels: ", MaxDCALevels);
      Print("Max Total Positions: ", MaxTotalPositions);
      Print("Initial TP: ", TPPoints, " points");
      Print("DCA Distance: ", DCADistance, " points");
      Print("Multiplier: ", Multiplier);
      Print("TP Reduction: ", TPReductionEnabled ? "ON" : "OFF");
      if(TPReductionEnabled)
      {
         Print("TP Reduction Level: ", TPReductionPositions, " positions");
         Print("Reduced TP: ", ReducedTP, " points");
      }
      Print("DD Reducer: ", DrawdownReducerEnabled ? "ON" : "OFF");
      if(DrawdownReducerEnabled)
      {
         Print("DD Reducer Level: ", TargetOrderLevel);
         Print("DD Reducer Threshold: ", DDPercentThreshold, "%");
      }
   }
   else if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      Print("Strategy 2: No DCA + SL Mode");
      Print("Max Positions: 1 Buy + 1 Sell");
      Print("Fixed TP: ", TPPoints, " points");
      Print("Fixed SL: ", SLPoints, " points");
      Print("DCA: DISABLED");
      Print("DD Reducer: DISABLED");
      Print("TP Reduction: DISABLED");
   }
   
   Print("Next Buy Level: L", NextBuyLevel);
   Print("Next Sell Level: L", NextSellLevel);
   if(MoneyManagementEnabled)
   {
      Print("Money Management: ON");
      Print("Balance per 0.01 lot: $", BalancePerLot);
      Print("Current base lot: ", GetBaseLotSize());
   }
   else
   {
      Print("Money Management: OFF");
   }
   Print("Auto Trade: ", AutoTradeEnabled ? "ON" : "OFF");
   Print("PERFORMANCE OPTIMIZATIONS: ENABLED");
   Print("====================");
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Initialize Strategy Parameters                                   |
//+------------------------------------------------------------------+
void InitializeStrategyParameters()
{
   // Initialize common parameters
   LotSize = InitialLotSize;
   MoneyManagementEnabled = EnableMoneyManagement;
   AutoTradeEnabled = EnableAutoTrade;
   
   if(CurrentStrategy == STRATEGY_DCA_GRID)
   {
      // Strategy 1: DCA Grid parameters
      TPPoints = S1_InitialTPPoints;
      SLPoints = 0;  // No SL in Strategy 1
      DCADistance = S1_InitialDCADistance;
      Multiplier = S1_InitialMultiplier;
      MaxDCALevels = S1_MaxDCALevels;
      MaxTotalPositions = S1_MaxTotalPositions;
      DrawdownReducerEnabled = S1_EnableDrawdownReducer;
      DDPercentThreshold = S1_DDPercentage;
      TargetOrderLevel = S1_CloseOrderLevel;
      TPReductionEnabled = S1_EnableTPReduction;
      TPReductionPositions = S1_TPReductionLevel;
      ReducedTP = S1_ReducedTPPoints;
   }
   else if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      // Strategy 2: No DCA + SL parameters
      TPPoints = S2_TPPoints;
      SLPoints = S2_SLPoints;
      DCADistance = 0;  // No DCA in Strategy 2
      Multiplier = 1.0; // No multiplier in Strategy 2
      MaxDCALevels = 1; // Only 1 position per direction
      MaxTotalPositions = 2; // Max 1 buy + 1 sell
      DrawdownReducerEnabled = false; // No DD Reducer in Strategy 2
      DDPercentThreshold = 0;
      TargetOrderLevel = 999; // Never trigger
      TPReductionEnabled = false; // No TP Reduction in Strategy 2
      TPReductionPositions = 999;
      ReducedTP = 0;
   }
}

//+------------------------------------------------------------------+
//| Get Strategy Name                                                |
//+------------------------------------------------------------------+
string GetStrategyName()
{
   if(CurrentStrategy == STRATEGY_DCA_GRID)
      return "Strategy 1: DCA Grid";
   else
      return "Strategy 2: No DCA + SL";
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Initialize Cache Structure                         |
//+------------------------------------------------------------------+
void InitializeCache()
{
   cache.buy_count = 0;
   cache.sell_count = 0;
   cache.total_positions = 0;
   cache.total_profit = 0;
   cache.buy_profit = 0;
   cache.sell_profit = 0;
   cache.buy_avg_price = 0;
   cache.sell_avg_price = 0;
   cache.buy_total_lots = 0;
   cache.sell_total_lots = 0;
   cache.last_update = 0;
   cache.needs_update = true;
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Update Cache Data                                  |
//+------------------------------------------------------------------+
void UpdateCache()
{
   // Only update cache if needed
   if(!cache.needs_update && TimeCurrent() - cache.last_update < 1) return;
   
   // Count orders and calculate profits in single loop
   cache.buy_count = 0;
   cache.sell_count = 0;
   cache.total_profit = 0;
   cache.buy_profit = 0;
   cache.sell_profit = 0;
   
   double buy_total_value = 0;
   double sell_total_value = 0;
   cache.buy_total_lots = 0;
   cache.sell_total_lots = 0;
   
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber)
      {
         double order_profit = OrderProfit() + OrderSwap() + OrderCommission();
         cache.total_profit += order_profit;
         
         if(OrderType() == OP_BUY)
         {
            cache.buy_count++;
            cache.buy_profit += order_profit;
            buy_total_value += OrderOpenPrice() * OrderLots();
            cache.buy_total_lots += OrderLots();
         }
         else if(OrderType() == OP_SELL)
         {
            cache.sell_count++;
            cache.sell_profit += order_profit;
            sell_total_value += OrderOpenPrice() * OrderLots();
            cache.sell_total_lots += OrderLots();
         }
      }
   }
   
   cache.total_positions = cache.buy_count + cache.sell_count;
   cache.buy_avg_price = (cache.buy_total_lots > 0) ? buy_total_value / cache.buy_total_lots : 0;
   cache.sell_avg_price = (cache.sell_total_lots > 0) ? sell_total_value / cache.sell_total_lots : 0;
   
   cache.last_update = TimeCurrent();
   cache.needs_update = false;
   
   // Check if panel data changed
   if(cache.buy_count != last_buy_count || cache.sell_count != last_sell_count ||
      MathAbs(cache.total_profit - last_total_profit) > 0.01 ||
      MathAbs(cache.buy_profit - last_buy_profit) > 0.01 ||
      MathAbs(cache.sell_profit - last_sell_profit) > 0.01)
   {
      panel_data_changed = true;
   }
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Mark Cache for Update                              |
//+------------------------------------------------------------------+
void InvalidateCache()
{
   cache.needs_update = true;
   panel_data_changed = true;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(!IsTesting() && !IsOptimization())
   {
      SavePanelSettings();
      SaveRuntimeValues();
   }
   DeleteAllObjects();
   DeleteLines();
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   static int tick_counter = 0;
   tick_counter++;
   
   // OPTIMIZATION: Update cache first
   UpdateCache();

   // Check Strategy 2 order history for SL/TP closes
   CheckS2OrderHistory();

   // OPTIMIZATION: Update panel less frequently
   if(tick_counter % update_frequency == 0 || panel_data_changed)
   {
      UpdatePanelOptimized();
      panel_data_changed = false;
   }

   // Check DD Reducer FIRST (only for Strategy 1)
   if(CurrentStrategy == STRATEGY_DCA_GRID)
   {
      CheckDrawdownReducer();
   }
   
   // Then manage positions (TP/SL)
   ManagePositions();
   
   UpdateLines();
   UpdateDrawdown();
   
   // Check for Auto Trade opportunities
   if(AutoTradeEnabled)
   {
      static datetime lastDebugTime = 0;
      static bool firstRun = true;
      
      if(firstRun)
      {
         Print("*** OnTick: Auto Trade is ENABLED and will check for signals ***");
         firstRun = false;
      }
      
      if(TimeCurrent() - lastDebugTime >= 60)
      {
         lastDebugTime = TimeCurrent();
         Print("OnTick: Auto Trade Active at ", TimeToStr(TimeCurrent(), TIME_DATE|TIME_SECONDS));
      }
      CheckAutoTradeSignals();
   }
   
   // Continuously check for DCA opportunities (only for Strategy 1)
   if(CurrentStrategy == STRATEGY_DCA_GRID)
   {
      CheckForDCA(OP_BUY);
      CheckForDCA(OP_SELL);
   }
}

//+------------------------------------------------------------------+
//| Chart Event Function                                             |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      HandleButtonClick(sparam);
   }
   else if(id == CHARTEVENT_OBJECT_DRAG)
   {
      HandlePanelDrag(sparam);
   }
}

//+------------------------------------------------------------------+
//| Calculate Base Lot Size with Money Management                    |
//+------------------------------------------------------------------+
double GetBaseLotSize()
{
   double baseLot = LotSize;
   
   if(MoneyManagementEnabled && BalancePerLot > 0)
   {
      // Calculate lot size based on account balance
      double accountBalance = AccountBalance();
      baseLot = (accountBalance / BalancePerLot) * 0.01;
      
      // Ensure minimum lot size
      if(baseLot < 0.01) baseLot = 0.01;
      
      Print("Money Management: Balance=$", DoubleToStr(accountBalance, 2), 
            " Calculated Lot=", DoubleToStr(baseLot, 2));
   }
   
   // Normalize to broker requirements
   double min_lot = MarketInfo(Symbol(), MODE_MINLOT);
   double max_lot = MarketInfo(Symbol(), MODE_MAXLOT);
   double lot_step = MarketInfo(Symbol(), MODE_LOTSTEP);
   
   baseLot = MathMax(min_lot, baseLot);
   baseLot = MathMin(max_lot, baseLot);
   baseLot = NormalizeDouble(baseLot / lot_step, 0) * lot_step;
   
   return baseLot;
}

//+------------------------------------------------------------------+
//| Check Strategy 2 Order History for SL/TP Closes                  |
//+------------------------------------------------------------------+
void CheckS2OrderHistory()
{
   if(CurrentStrategy != STRATEGY_NO_DCA_SL) return;

   // Check for closed buy orders
   if(S2_LastBuyTicket > 0)
   {
      // Check if our last buy order is still open
      bool found = false;
      for(int i = 0; i < OrdersTotal(); i++)
      {
         if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) &&
            OrderTicket() == S2_LastBuyTicket)
         {
            found = true;
            break;
         }
      }

      // If not found in open orders, check history
      if(!found)
      {
         if(OrderSelect(S2_LastBuyTicket, SELECT_BY_TICKET, MODE_HISTORY))
         {
            double profit = OrderProfit() + OrderSwap() + OrderCommission();

            if(profit < 0)  // Loss - SL hit
            {
               S2_BuyConsecutiveLosses++;
               if(S2_BuyConsecutiveLosses > S2_MaxMultiplierLevel)
                  S2_BuyConsecutiveLosses = S2_MaxMultiplierLevel;
               Print("S2 Buy SL Hit! Consecutive losses: ", S2_BuyConsecutiveLosses);
            }
            else  // Win - TP hit
            {
               S2_BuyConsecutiveLosses = 0;
               Print("S2 Buy TP Hit! Resetting consecutive losses to 0");
            }
         }
         S2_LastBuyTicket = 0;  // Reset tracker
      }
   }

   // Check for closed sell orders
   if(S2_LastSellTicket > 0)
   {
      // Check if our last sell order is still open
      bool found = false;
      for(int i = 0; i < OrdersTotal(); i++)
      {
         if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) &&
            OrderTicket() == S2_LastSellTicket)
         {
            found = true;
            break;
         }
      }

      // If not found in open orders, check history
      if(!found)
      {
         if(OrderSelect(S2_LastSellTicket, SELECT_BY_TICKET, MODE_HISTORY))
         {
            double profit = OrderProfit() + OrderSwap() + OrderCommission();

            if(profit < 0)  // Loss - SL hit
            {
               S2_SellConsecutiveLosses++;
               if(S2_SellConsecutiveLosses > S2_MaxMultiplierLevel)
                  S2_SellConsecutiveLosses = S2_MaxMultiplierLevel;
               Print("S2 Sell SL Hit! Consecutive losses: ", S2_SellConsecutiveLosses);
            }
            else  // Win - TP hit
            {
               S2_SellConsecutiveLosses = 0;
               Print("S2 Sell TP Hit! Resetting consecutive losses to 0");
            }
         }
         S2_LastSellTicket = 0;  // Reset tracker
      }
   }
}

//+------------------------------------------------------------------+
//| Get Strategy 2 Lot Multiplier                                    |
//+------------------------------------------------------------------+
double GetS2LotMultiplier(int order_type)
{
   if(CurrentStrategy != STRATEGY_NO_DCA_SL) return 1.0;

   int losses = (order_type == OP_BUY) ? S2_BuyConsecutiveLosses : S2_SellConsecutiveLosses;

   if(losses == 0) return 1.0;

   // Calculate multiplier: base * (multiplier ^ losses)
   double mult = MathPow(S2_LossMultiplier, losses);

   Print("S2 Lot Multiplier for ", (order_type == OP_BUY ? "Buy" : "Sell"),
         ": ", mult, " (", losses, " consecutive losses)");

   return mult;
}

//+------------------------------------------------------------------+
//| Open Buy Order                                                   |
//+------------------------------------------------------------------+
void OpenBuyOrder()
{
   RefreshRates();
   
   // OPTIMIZATION: Use cached values
   UpdateCache();
   
   // Check strategy-specific limits
   int max_buys = (CurrentStrategy == STRATEGY_NO_DCA_SL) ? 1 : MaxDCALevels;
   int max_total = (CurrentStrategy == STRATEGY_NO_DCA_SL) ? 2 : MaxTotalPositions;
   
   Print("OpenBuyOrder: Strategy=", GetStrategyName(), 
         " Current Buy positions: ", cache.buy_count, "/", max_buys, 
         " Total positions: ", cache.total_positions, "/", max_total);
   
   if(cache.buy_count >= max_buys)
   {
      Print("Cannot open Buy order - Max ", (CurrentStrategy == STRATEGY_NO_DCA_SL ? "buy position" : "DCA levels"), " reached");
      UpdateStatus("Max Buy " + (CurrentStrategy == STRATEGY_NO_DCA_SL ? "position" : "levels") + " reached");
      return;
   }
   
   if(cache.total_positions >= max_total)
   {
      Print("Cannot open Buy order - Max total positions reached");
      UpdateStatus("Max total positions reached");
      return;
   }
   
   double price = Ask;
   double sl = 0;
   double tp = 0;
   
   // Set SL/TP for Strategy 2
   if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      sl = price - SLPoints * Point;
      tp = price + TPPoints * Point;
      Print("Strategy 2 Buy: SL=", sl, " TP=", tp);
   }
   
   Print("OpenBuyOrder: Ask=", price, " LotSize=", LotSize);
   
   // Check if we just opened an order at this price
   if(LastBuyOrderTime > 0 && TimeCurrent() - LastBuyOrderTime < 5 && 
      MathAbs(price - LastBuyOrderPrice) < 5 * Point)
   {
      UpdateStatus("Buy order rejected - duplicate price");
      return;
   }
   
   // Calculate lot size based on DCA level and multiplier
   double currentLotSize = GetBaseLotSize();  // Use money management calculation
   
   // Apply multiplier for DCA orders (Strategy 1 only)
   if(CurrentStrategy == STRATEGY_DCA_GRID && cache.buy_count > 0)
   {
      for(int i = 0; i < cache.buy_count; i++)
      {
         currentLotSize = currentLotSize * Multiplier;
      }
   }

   // Apply S2 loss multiplier (martingale for Strategy 2)
   if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      double s2Mult = GetS2LotMultiplier(OP_BUY);
      currentLotSize = currentLotSize * s2Mult;
   }
   
   // Normalize lot size to broker requirements
   double min_lot = MarketInfo(Symbol(), MODE_MINLOT);
   double max_lot = MarketInfo(Symbol(), MODE_MAXLOT);
   double lot_step = MarketInfo(Symbol(), MODE_LOTSTEP);
   
   currentLotSize = MathMax(min_lot, currentLotSize);
   currentLotSize = MathMin(max_lot, currentLotSize);
   currentLotSize = NormalizeDouble(currentLotSize / lot_step, 0) * lot_step;
   
   // Use persistent level counter
   int order_level = NextBuyLevel;
   string comment = "Buy L" + IntegerToString(order_level) + " [S" + IntegerToString(CurrentStrategy) + "]";
   Print("Buy Order: Level=", order_level, " Lots=", currentLotSize, " Price=", price);
   
   int ticket = OrderSend(Symbol(), OP_BUY, currentLotSize, price, 3, sl, tp, 
                         comment, MagicNumber, 0, BuyColor);
   
   if(ticket > 0)
   {
      TotalTradesCount++;
      LastBuyOrderTime = TimeCurrent();
      LastBuyOrderPrice = price;
      NextBuyLevel++;  // Increment for next order
      SaveLevelCounters();  // Save immediately
      UpdateStatus("Buy L" + IntegerToString(order_level) + " opened: " + DoubleToStr(currentLotSize, 2) + " lots");
      Print("Buy order opened successfully. Ticket=", ticket, " Level=", order_level);
      Print("Next Buy Level will be: L", NextBuyLevel);

      // Store ticket for S2 loss tracking
      if(CurrentStrategy == STRATEGY_NO_DCA_SL)
      {
         S2_LastBuyTicket = ticket;
         Print("S2 Buy ticket stored: ", ticket, " Consecutive losses: ", S2_BuyConsecutiveLosses);
      }

      // OPTIMIZATION: Invalidate cache after order
      InvalidateCache();
   }
   else
   {
      int error = GetLastError();
      UpdateStatus("Error opening buy order: " + IntegerToString(error));
      Print("Error opening buy order: ", error);
   }
}

//+------------------------------------------------------------------+
//| Open Sell Order                                                  |
//+------------------------------------------------------------------+
void OpenSellOrder()
{
   RefreshRates();
   
   // OPTIMIZATION: Use cached values
   UpdateCache();
   
   // Check strategy-specific limits
   int max_sells = (CurrentStrategy == STRATEGY_NO_DCA_SL) ? 1 : MaxDCALevels;
   int max_total = (CurrentStrategy == STRATEGY_NO_DCA_SL) ? 2 : MaxTotalPositions;
   
   Print("OpenSellOrder: Strategy=", GetStrategyName(), 
         " Current Sell positions: ", cache.sell_count, "/", max_sells, 
         " Total positions: ", cache.total_positions, "/", max_total);
   
   if(cache.sell_count >= max_sells)
   {
      Print("Cannot open Sell order - Max ", (CurrentStrategy == STRATEGY_NO_DCA_SL ? "sell position" : "DCA levels"), " reached");
      UpdateStatus("Max Sell " + (CurrentStrategy == STRATEGY_NO_DCA_SL ? "position" : "levels") + " reached");
      return;
   }
   
   if(cache.total_positions >= max_total)
   {
      Print("Cannot open Sell order - Max total positions reached");
      UpdateStatus("Max total positions reached");
      return;
   }
   
   double price = Bid;
   double sl = 0;
   double tp = 0;
   
   // Set SL/TP for Strategy 2
   if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      sl = price + SLPoints * Point;
      tp = price - TPPoints * Point;
      Print("Strategy 2 Sell: SL=", sl, " TP=", tp);
   }
   
   Print("OpenSellOrder: Bid=", price, " LotSize=", LotSize);
   
   // Check if we just opened an order at this price
   if(LastSellOrderTime > 0 && TimeCurrent() - LastSellOrderTime < 5 && 
      MathAbs(price - LastSellOrderPrice) < 5 * Point)
   {
      UpdateStatus("Sell order rejected - duplicate price");
      return;
   }
   
   // Calculate lot size based on DCA level and multiplier
   double currentLotSize = GetBaseLotSize();  // Use money management calculation
   
   // Apply multiplier for DCA orders (Strategy 1 only)
   if(CurrentStrategy == STRATEGY_DCA_GRID && cache.sell_count > 0)
   {
      for(int i = 0; i < cache.sell_count; i++)
      {
         currentLotSize = currentLotSize * Multiplier;
      }
   }

   // Apply S2 loss multiplier (martingale for Strategy 2)
   if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      double s2Mult = GetS2LotMultiplier(OP_SELL);
      currentLotSize = currentLotSize * s2Mult;
   }

   // Normalize lot size to broker requirements
   double min_lot = MarketInfo(Symbol(), MODE_MINLOT);
   double max_lot = MarketInfo(Symbol(), MODE_MAXLOT);
   double lot_step = MarketInfo(Symbol(), MODE_LOTSTEP);

   currentLotSize = MathMax(min_lot, currentLotSize);
   currentLotSize = MathMin(max_lot, currentLotSize);
   currentLotSize = NormalizeDouble(currentLotSize / lot_step, 0) * lot_step;

   // Use persistent level counter
   int order_level = NextSellLevel;
   string comment = "Sell L" + IntegerToString(order_level) + " [S" + IntegerToString(CurrentStrategy) + "]";
   Print("Sell Order: Level=", order_level, " Lots=", currentLotSize, " Price=", price);

   int ticket = OrderSend(Symbol(), OP_SELL, currentLotSize, price, 3, sl, tp,
                         comment, MagicNumber, 0, SellColor);

   if(ticket > 0)
   {
      TotalTradesCount++;
      LastSellOrderTime = TimeCurrent();
      LastSellOrderPrice = price;
      NextSellLevel++;  // Increment for next order
      SaveLevelCounters();  // Save immediately
      UpdateStatus("Sell L" + IntegerToString(order_level) + " opened: " + DoubleToStr(currentLotSize, 2) + " lots");
      Print("Sell order opened successfully. Ticket=", ticket, " Level=", order_level);
      Print("Next Sell Level will be: L", NextSellLevel);

      // Store ticket for S2 loss tracking
      if(CurrentStrategy == STRATEGY_NO_DCA_SL)
      {
         S2_LastSellTicket = ticket;
         Print("S2 Sell ticket stored: ", ticket, " Consecutive losses: ", S2_SellConsecutiveLosses);
      }

      // OPTIMIZATION: Invalidate cache after order
      InvalidateCache();
   }
   else
   {
      int error = GetLastError();
      UpdateStatus("Error opening sell order: " + IntegerToString(error));
      Print("Error opening sell order: ", error);
   }
}

//+------------------------------------------------------------------+
//| Check for DCA Opportunities                                      |
//+------------------------------------------------------------------+
void CheckForDCA(int order_type)
{
   // DCA only for Strategy 1
   if(CurrentStrategy != STRATEGY_DCA_GRID) return;
   
   // First check if paused
   if(order_type == OP_BUY && BuyPaused) return;
   if(order_type == OP_SELL && SellPaused) return;
   
   // OPTIMIZATION: Use cached count
   UpdateCache();
   int count = (order_type == OP_BUY) ? cache.buy_count : cache.sell_count;
   if(count == 0) return;
   
   // IMPORTANT: Check against MaxDCALevels
   if(count >= MaxDCALevels) 
   {
      Print("DCA: Maximum levels reached for ", (order_type == OP_BUY ? "BUY" : "SELL"), " orders: ", count, "/", MaxDCALevels);
      return;
   }
   
   // Check total positions limit
   if(cache.total_positions >= MaxTotalPositions) 
   {
      Print("DCA: Maximum total positions reached: ", cache.total_positions, "/", MaxTotalPositions);
      return;
   }
   
   double last_price = GetLastOrderPrice(order_type);
   if(last_price == 0) return;
   
   RefreshRates();
   double current_price = (order_type == OP_BUY) ? Ask : Bid;
   double distance = MathAbs(current_price - last_price) / Point;
   
   // For BUY orders: price should move DOWN (current < last) to trigger DCA
   // For SELL orders: price should move UP (current > last) to trigger DCA
   bool should_dca = false;
   
   if(order_type == OP_BUY && current_price < last_price && distance >= DCADistance)
   {
      should_dca = true;
   }
   else if(order_type == OP_SELL && current_price > last_price && distance >= DCADistance)
   {
      should_dca = true;
   }
   
   if(should_dca)
   {
      if(order_type == OP_BUY)
      {
         Print("DCA Buy Level ", count + 1, " triggered - Distance: ", DoubleToStr(distance, 0), " pips");
         OpenBuyOrder();
      }
      else if(order_type == OP_SELL)
      {
         Print("DCA Sell Level ", count + 1, " triggered - Distance: ", DoubleToStr(distance, 0), " pips");
         OpenSellOrder();
      }
   }
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Count Orders by Type (using cache when possible)   |
//+------------------------------------------------------------------+
int CountOrders(int order_type)
{
   // Use cached values if available and recent
   if(!cache.needs_update && TimeCurrent() - cache.last_update < 1)
   {
      if(order_type == OP_BUY) return cache.buy_count;
      if(order_type == OP_SELL) return cache.sell_count;
   }
   
   // Fallback to fresh count
   int count = 0;
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         count++;
      }
   }
   
   return count;
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Get Total Positions (using cache when possible)    |
//+------------------------------------------------------------------+
int GetTotalPositions()
{
   // Use cached values if available and recent
   if(!cache.needs_update && TimeCurrent() - cache.last_update < 1)
   {
      return cache.total_positions;
   }
   
   // Fallback to fresh count
   int count = 0;
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber)
      {
         count++;
      }
   }
   
   return count;
}

//+------------------------------------------------------------------+
//| Get Last Order Price                                             |
//+------------------------------------------------------------------+
double GetLastOrderPrice(int order_type)
{
   double price = 0;
   datetime latest_time = 0;
   
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         if(OrderOpenTime() > latest_time)
         {
            latest_time = OrderOpenTime();
            price = OrderOpenPrice();
         }
      }
   }
   return price;
}

//+------------------------------------------------------------------+
//| Check Auto Trade Signals                                         |
//+------------------------------------------------------------------+
void CheckAutoTradeSignals()
{
   // First check if we should even be checking
   if(!AutoTradeEnabled) 
   {
      Print("Auto Trade is DISABLED!");
      return;
   }
   
   // Limit check frequency
   if(TimeCurrent() - LastAutoTradeCheck < CheckIntervalSeconds) return;
   LastAutoTradeCheck = TimeCurrent();
   
   // OPTIMIZATION: Use cached counts
   UpdateCache();
   
   // Get indicator values - IMPORTANT: Check for valid values
   double bb_upper = iBands(Symbol(), 0, BBPeriod, BBDeviation, 0, PRICE_CLOSE, MODE_UPPER, 1);
   double bb_lower = iBands(Symbol(), 0, BBPeriod, BBDeviation, 0, PRICE_CLOSE, MODE_LOWER, 1);
   double bb_middle = iBands(Symbol(), 0, BBPeriod, BBDeviation, 0, PRICE_CLOSE, MODE_MAIN, 1);
   double rsi = iRSI(Symbol(), 0, RSIPeriod, PRICE_CLOSE, 1);
   double close_price = iClose(Symbol(), 0, 1);
   
   // Validate indicator values
   if(bb_upper == 0 || bb_lower == 0 || rsi == 0 || close_price == 0)
   {
      Print("Invalid indicator values - skipping check");
      return;
   }
   
   // Use current prices for actual trading
   RefreshRates();
   double current_ask = Ask;
   double current_bid = Bid;
   
   // Always show debug info
   static int debugCounter = 0;
   debugCounter++;
   
   // Show debug every 12 checks (60 seconds)
   if(debugCounter % 12 == 0 || debugCounter == 1) // Also show on first check
   {
      Print("=== Auto Trade Debug Info ===");
      Print("Time: ", TimeToStr(TimeCurrent(), TIME_DATE|TIME_SECONDS));
      Print("Auto Trade Enabled: ", AutoTradeEnabled);
      Print("Buy Count: ", cache.buy_count, " Sell Count: ", cache.sell_count);
      Print("Close[1]: ", DoubleToStr(close_price, Digits));
      Print("BB Upper: ", DoubleToStr(bb_upper, Digits), " BB Lower: ", DoubleToStr(bb_lower, Digits));
      Print("RSI: ", DoubleToStr(rsi, 2), " (Period: ", RSIPeriod, ")");
      Print("RSI Overbought: ", RSIOverbought, " RSI Oversold: ", RSIOversold);
      Print("Buy Paused: ", BuyPaused, " Sell Paused: ", SellPaused);
      Print("Total Positions: ", cache.total_positions, " Max: ", MaxTotalPositions);
      
      // Check conditions separately
      if(cache.buy_count == 0 && !BuyPaused)
      {
         bool bb_buy_condition = close_price < bb_lower;
         bool rsi_buy_condition = rsi < RSIOversold;
         Print("BUY - BB Condition: ", bb_buy_condition, " (", DoubleToStr(close_price, Digits), " < ", DoubleToStr(bb_lower, Digits), ")");
         Print("BUY - RSI Condition: ", rsi_buy_condition, " (", DoubleToStr(rsi, 2), " < ", RSIOversold, ")");
         Print("BUY - Both conditions met: ", (bb_buy_condition && rsi_buy_condition));
      }
      
      if(cache.sell_count == 0 && !SellPaused)
      {
         bool bb_sell_condition = close_price > bb_upper;
         bool rsi_sell_condition = rsi > RSIOverbought;
         Print("SELL - BB Condition: ", bb_sell_condition, " (", DoubleToStr(close_price, Digits), " > ", DoubleToStr(bb_upper, Digits), ")");
         Print("SELL - RSI Condition: ", rsi_sell_condition, " (", DoubleToStr(rsi, 2), " > ", RSIOverbought, ")");
         Print("SELL - Both conditions met: ", (bb_sell_condition && rsi_sell_condition));
      }
      Print("=============================");
   }
   
   // Check for BUY signal - Allow if no buy positions (sell positions OK)
   if(cache.buy_count == 0 && !BuyPaused && cache.total_positions < MaxTotalPositions)
   {
      // Double-check buy count doesn't exceed MaxDCALevels
      if(cache.buy_count < MaxDCALevels)
      {
         if(close_price < bb_lower && rsi < RSIOversold)
         {
            Print("*** AUTO TRADE BUY SIGNAL TRIGGERED! ***");
            Print("Time: ", TimeToStr(TimeCurrent(), TIME_DATE|TIME_SECONDS));
            Print("Price (", DoubleToStr(close_price, Digits), ") < BB Lower (", DoubleToStr(bb_lower, Digits), ")");
            Print("RSI (", DoubleToStr(rsi, 2), ") < Oversold (", RSIOversold, ")");
            Print("Opening BUY order...");
            OpenBuyOrder();
            UpdateStatus("Auto Buy: BB=" + DoubleToStr(close_price, Digits) + " RSI=" + DoubleToStr(rsi, 1));
         }
      }
   }
   
   // Check for SELL signal - Allow if no sell positions (buy positions OK)
   if(cache.sell_count == 0 && !SellPaused && cache.total_positions < MaxTotalPositions)
   {
      // Double-check sell count doesn't exceed MaxDCALevels
      if(cache.sell_count < MaxDCALevels)
      {
         if(close_price > bb_upper && rsi > RSIOverbought)
         {
            Print("*** AUTO TRADE SELL SIGNAL TRIGGERED! ***");
            Print("Time: ", TimeToStr(TimeCurrent(), TIME_DATE|TIME_SECONDS));
            Print("Price (", DoubleToStr(close_price, Digits), ") > BB Upper (", DoubleToStr(bb_upper, Digits), ")");
            Print("RSI (", DoubleToStr(rsi, 2), ") > Overbought (", RSIOverbought, ")");
            Print("Opening SELL order...");
            OpenSellOrder();
            UpdateStatus("Auto Sell: BB=" + DoubleToStr(close_price, Digits) + " RSI=" + DoubleToStr(rsi, 1));
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Manage Positions (TP/SL Logic)                                   |
//+------------------------------------------------------------------+
void ManagePositions()
{
   // OPTIMIZATION: Use cached values
   UpdateCache();
   
   RefreshRates();
   
   if(CurrentStrategy == STRATEGY_DCA_GRID)
   {
      // Strategy 1: Manage average price TP
      // Manage Buy Positions TP only
      if(cache.buy_total_lots > 0 && TPPoints > 0)
   {
      // Determine which TP to use based on position count
      double current_tp_points = TPPoints;
      
      if(TPReductionEnabled && cache.buy_count >= TPReductionPositions)
      {
         current_tp_points = ReducedTP;
         static bool buy_tp_reduced_msg = false;
         if(!buy_tp_reduced_msg)
         {
            Print("Buy TP REDUCED to ", ReducedTP, " points (", cache.buy_count, " positions)");
            UpdateStatus("Buy TP reduced to " + DoubleToStr(ReducedTP, 0) + " pts (" + IntegerToString(cache.buy_count) + " pos)");
            buy_tp_reduced_msg = true;
         }
      }
      else
      {
         static bool buy_tp_reduced_msg = true;
         buy_tp_reduced_msg = false;
      }
      
      double buy_tp = cache.buy_avg_price + current_tp_points * Point;
      if(Bid >= buy_tp)
      {
         CloseAllBuyOrders();
         UpdateStatus("TP hit for Buy at " + DoubleToStr(buy_tp, Digits) + " (" + DoubleToStr(current_tp_points, 0) + " pts)");
         
         DisplayProfitOnChart("BUY TP", cache.buy_profit, Bid);
      }
   }
   
   // Manage Sell Positions TP only
   if(cache.sell_total_lots > 0 && TPPoints > 0)
   {
      // Determine which TP to use based on position count
      double current_tp_points = TPPoints;
      
      if(TPReductionEnabled && cache.sell_count >= TPReductionPositions)
      {
         current_tp_points = ReducedTP;
         static bool sell_tp_reduced_msg = false;
         if(!sell_tp_reduced_msg)
         {
            Print("Sell TP REDUCED to ", ReducedTP, " points (", cache.sell_count, " positions)");
            UpdateStatus("Sell TP reduced to " + DoubleToStr(ReducedTP, 0) + " pts (" + IntegerToString(cache.sell_count) + " pos)");
            sell_tp_reduced_msg = true;
         }
      }
      else
      {
         static bool sell_tp_reduced_msg = true;
         sell_tp_reduced_msg = false;
      }
      
      double sell_tp = cache.sell_avg_price - current_tp_points * Point;
      if(Ask <= sell_tp)
      {
         CloseAllSellOrders();
         UpdateStatus("TP hit for Sell at " + DoubleToStr(sell_tp, Digits) + " (" + DoubleToStr(current_tp_points, 0) + " pts)");
         
         DisplayProfitOnChart("SELL TP", cache.sell_profit, Ask);
      }
   }
   }
   else if(CurrentStrategy == STRATEGY_NO_DCA_SL)
   {
      // Strategy 2: Individual TP/SL are set on orders
      // No additional management needed
   }
}

//+------------------------------------------------------------------+
//| Calculate Average Price                                          |
//+------------------------------------------------------------------+
void CalculateAveragePrice(int order_type, double &avg_price, double &total_lots)
{
   // OPTIMIZATION: Use cached values if available
   if(!cache.needs_update && TimeCurrent() - cache.last_update < 1)
   {
      if(order_type == OP_BUY)
      {
         avg_price = cache.buy_avg_price;
         total_lots = cache.buy_total_lots;
         return;
      }
      else if(order_type == OP_SELL)
      {
         avg_price = cache.sell_avg_price;
         total_lots = cache.sell_total_lots;
         return;
      }
   }
   
   // Fallback to fresh calculation
   double total_value = 0;
   total_lots = 0;
   
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         total_value += OrderOpenPrice() * OrderLots();
         total_lots += OrderLots();
      }
   }
   
   avg_price = (total_lots > 0) ? total_value / total_lots : 0;
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Get Total Profit (using cache when possible)       |
//+------------------------------------------------------------------+
double GetTotalProfit()
{
   // Use cached values if available and recent
   if(!cache.needs_update && TimeCurrent() - cache.last_update < 1)
   {
      return cache.total_profit;
   }
   
   // Fallback to fresh calculation
   double total_profit = 0;
   
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber)
      {
         total_profit += OrderProfit() + OrderSwap() + OrderCommission();
      }
   }
   
   return total_profit;
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Get Profit by Type (using cache when possible)     |
//+------------------------------------------------------------------+
double GetProfitByType(int order_type)
{
   // Use cached values if available and recent
   if(!cache.needs_update && TimeCurrent() - cache.last_update < 1)
   {
      if(order_type == OP_BUY) return cache.buy_profit;
      if(order_type == OP_SELL) return cache.sell_profit;
   }
   
   // Fallback to fresh calculation
   double profit = 0;
   
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         profit += OrderProfit() + OrderSwap() + OrderCommission();
      }
   }
   
   return profit;
}

//+------------------------------------------------------------------+
//| Close All Buy Orders                                             |
//+------------------------------------------------------------------+
void CloseAllBuyOrders()
{
   CloseOrdersByType(OP_BUY, "MANUAL");
}

//+------------------------------------------------------------------+
//| Close All Sell Orders                                            |
//+------------------------------------------------------------------+
void CloseAllSellOrders()
{
   CloseOrdersByType(OP_SELL, "MANUAL");
}

//+------------------------------------------------------------------+
//| Close Orders Helper Function                                     |
//+------------------------------------------------------------------+
void CloseOrdersByType(int order_type, string source)
{
   int closed_count = 0;
   double total_profit = 0;
   RefreshRates();
   
   string order_type_str = (order_type == OP_BUY) ? "Buy" : "Sell";
   double close_price = (order_type == OP_BUY) ? Bid : Ask;
   
   // Debug - print call stack
   Print(">>> Close", order_type_str, "Orders called from: ", source, " <<<");
   
   // First calculate total profit
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         total_profit += OrderProfit() + OrderSwap() + OrderCommission();
      }
   }
   
   // Then close orders
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         Print("Closing ", order_type_str, " Order: Ticket=", OrderTicket(), 
               " OpenPrice=", OrderOpenPrice(), " Current=", close_price, 
               " Profit=", OrderProfit());
         bool result = OrderClose(OrderTicket(), OrderLots(), close_price, 3, clrRed);
         if(result) 
         {
            closed_count++;
         }
      }
   }
   
   if(closed_count > 0)
   {
      UpdateStatus("Closed " + IntegerToString(closed_count) + " " + order_type_str + " orders");
      if(total_profit != 0)
         DisplayProfitOnChart(order_type_str + " CLOSE", total_profit, close_price);
      
      // OPTIMIZATION: Invalidate cache after closing orders
      InvalidateCache();
   }
}

//+------------------------------------------------------------------+
//| Emergency Close All                                              |
//+------------------------------------------------------------------+
void EmergencyCloseAll()
{
   Print(">>> EmergencyCloseAll - FROM EMERGENCY BUTTON <<<");
   int closed_count = 0;
   double total_profit = 0;
   
   // First calculate total profit
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber)
      {
         total_profit += OrderProfit() + OrderSwap() + OrderCommission();
      }
   }
   
   // Then close all orders
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber)
      {
         double close_price = (OrderType() == OP_BUY) ? Bid : Ask;
         bool result = OrderClose(OrderTicket(), OrderLots(), close_price, 3, clrRed);
         if(result) closed_count++;
      }
   }
   
   UpdateStatus("STOP EXECUTED - " + IntegerToString(closed_count) + " positions closed!");
   
   // Display profit on chart
   if(closed_count > 0 && total_profit != 0)
   {
      DisplayProfitOnChart("EMERGENCY STOP", total_profit, (Bid + Ask) / 2);
   }
   
   // OPTIMIZATION: Invalidate cache after emergency close
   InvalidateCache();
}

//+------------------------------------------------------------------+
//| Check Drawdown Reducer                                           |
//+------------------------------------------------------------------+
void CheckDrawdownReducer()
{
   if(!DrawdownReducerEnabled) return;
   
   // Check both buy and sell positions
   CheckDrawdownReducerByType(OP_BUY);
   CheckDrawdownReducerByType(OP_SELL);
}

//+------------------------------------------------------------------+
//| Check Drawdown Reducer by Order Type                             |
//+------------------------------------------------------------------+
void CheckDrawdownReducerByType(int order_type)
{
   // OPTIMIZATION: Use cached count
   UpdateCache();
   int position_count = (order_type == OP_BUY) ? cache.buy_count : cache.sell_count;
   
   if(position_count < TargetOrderLevel) 
   {
      // Not enough positions yet
      return;
   }
   
   // Find newest (highest level) and oldest (lowest level) positions
   int highest_level = 0;
   int lowest_level = 999999;
   int highest_level_ticket = -1;
   int lowest_level_ticket = -1;
   double highest_level_profit = 0;
   double lowest_level_profit = 0;
   datetime newest_time = 0;
   datetime oldest_time = TimeCurrent();
   
   if(DDReducerDebug)
   {
      Print("=== DD REDUCER SCAN START (", (order_type == OP_BUY ? "BUY" : "SELL"), ") ===");
      Print("Looking for newest + oldest pair from ", position_count, " positions");
   }
   
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber && OrderType() == order_type)
      {
         int order_level = GetOrderLevel(OrderTicket());
         double order_profit = OrderProfit() + OrderSwap() + OrderCommission();
         datetime order_time = OrderOpenTime();
         
         if(DDReducerDebug)
         {
            Print("Position: Ticket=", OrderTicket(), 
                  " Level=", order_level, " Comment='", OrderComment(), 
                  "' Profit=$", DoubleToStr(order_profit, 2),
                  " Time=", TimeToStr(order_time, TIME_DATE|TIME_SECONDS));
         }
         
         // Track highest level (newest position)
         if(order_level > highest_level || (order_level == highest_level && order_time > newest_time))
         {
            highest_level = order_level;
            highest_level_ticket = OrderTicket();
            highest_level_profit = order_profit;
            newest_time = order_time;
         }
         
         // Track lowest level (oldest existing position)
         if(order_level < lowest_level || (order_level == lowest_level && order_time < oldest_time))
         {
            lowest_level = order_level;
            lowest_level_ticket = OrderTicket();
            lowest_level_profit = order_profit;
            oldest_time = order_time;
         }
      }
   }
   
   if(DDReducerDebug && position_count > 0)
   {
      Print("Total positions: ", position_count, " (Need ", TargetOrderLevel, ")");
      Print("Newest: Level ", highest_level, " Ticket ", highest_level_ticket, " P/L $", DoubleToStr(highest_level_profit, 2));
      Print("Oldest: Level ", lowest_level, " Ticket ", lowest_level_ticket, " P/L $", DoubleToStr(lowest_level_profit, 2));
      Print("=== DD REDUCER SCAN END ===");
   }
   
   // Check if we have both required positions
   if(highest_level_ticket == -1 || lowest_level_ticket == -1) 
   {
      return;
   }
   
   // Don't close if they're the same ticket (shouldn't happen unless only 1 position)
   if(highest_level_ticket == lowest_level_ticket)
   {
      return;
   }
   
   string order_type_str = (order_type == OP_BUY) ? "Buy" : "Sell";
   
   // Calculate net result
   double net_result = highest_level_profit + lowest_level_profit;
   
   // Skip if net result is negative or zero
   if(net_result <= 0)
   {
      if(DDReducerDebug)
      {
         Print("DD Reducer: Net result not positive ($", DoubleToStr(net_result, 2), ") - skipping");
      }
      return;
   }
   
   // PERCENTAGE ALWAYS ENFORCED - Calculate required profit based on positions
   double base_amount = 0;
   string calculation_method = "";
   
   // Method 1: If at least one position has a loss, use that loss as base
   if(highest_level_profit < 0 || lowest_level_profit < 0)
   {
      if(highest_level_profit < 0 && lowest_level_profit < 0)
      {
         // Both are losses, use the larger loss
         base_amount = MathMax(MathAbs(highest_level_profit), MathAbs(lowest_level_profit));
         calculation_method = "Larger loss of two";
      }
      else if(highest_level_profit < 0)
      {
         base_amount = MathAbs(highest_level_profit);
         calculation_method = "Newest position loss";
      }
      else
      {
         base_amount = MathAbs(lowest_level_profit);
         calculation_method = "Oldest position loss";
      }
   }
   // Method 2: Both profitable - use smaller profit as base (conservative approach)
   else
   {
      base_amount = MathMin(MathAbs(highest_level_profit), MathAbs(lowest_level_profit));
      calculation_method = "Smaller profit (both positive)";
   }
   
   // Calculate required profit
   double required_profit = base_amount * DDPercentThreshold / 100.0;
   bool threshold_met = (net_result >= required_profit);
   
   // Get total P/L for context
   double total_profit = (order_type == OP_BUY) ? cache.buy_profit : cache.sell_profit;
   
   // Always print detailed analysis when debugging
   if(DDReducerDebug || (net_result > 0 && net_result >= required_profit * 0.8))
   {
      Print(">>> DD REDUCER ANALYSIS (PERCENTAGE ENFORCED) <<<");
      Print("Type: ", order_type_str, " Total positions: ", position_count);
      Print("Total P/L: $", DoubleToStr(total_profit, 2));
      Print("Pair: L", highest_level, " ($", DoubleToStr(highest_level_profit, 2), 
            ") + L", lowest_level, " ($", DoubleToStr(lowest_level_profit, 2), ")");
      Print("Net result: $", DoubleToStr(net_result, 2));
      Print("Base amount: $", DoubleToStr(base_amount, 2), " (", calculation_method, ")");
      Print("Required profit (", DDPercentThreshold, "%): $", DoubleToStr(required_profit, 2));
      Print("Threshold met: ", threshold_met ? "YES" : "NO", 
            " (", DoubleToStr(net_result/base_amount*100, 1), "% of base)");
   }
   
   // Execute closing ONLY if threshold is met
   if(threshold_met && net_result > 0)
   {
      RefreshRates();
      double close_price_newest = 0, close_price_oldest = 0;
      double lots_newest = 0, lots_oldest = 0;
      
      // Get details for newest order
      if(OrderSelect(highest_level_ticket, SELECT_BY_TICKET))
      {
         close_price_newest = (OrderType() == OP_BUY) ? Bid : Ask;
         lots_newest = OrderLots();
      }
      
      // Get details for oldest order
      if(OrderSelect(lowest_level_ticket, SELECT_BY_TICKET))
      {
         close_price_oldest = (OrderType() == OP_BUY) ? Bid : Ask;
         lots_oldest = OrderLots();
      }
      
      // Close both orders
      bool result1 = false, result2 = false;
      
      Print("*** EXECUTING DD REDUCER (PERCENTAGE MET) ***");
      Print("Net profit $", DoubleToStr(net_result, 2), " is ", 
            DoubleToStr(net_result/base_amount*100, 1), "% of base $", DoubleToStr(base_amount, 2));
      
      // Close newest
      if(OrderSelect(highest_level_ticket, SELECT_BY_TICKET))
      {
         Print("Closing ", order_type_str, " L", highest_level, " (Newest): T", highest_level_ticket, 
               " Lots=", DoubleToStr(lots_newest, 2), " P/L=$", DoubleToStr(highest_level_profit, 2));
         result1 = OrderClose(highest_level_ticket, lots_newest, close_price_newest, 3, clrOrange);
      }
      
      // Close oldest
      if(OrderSelect(lowest_level_ticket, SELECT_BY_TICKET))
      {
         Print("Closing ", order_type_str, " L", lowest_level, " (Oldest): T", lowest_level_ticket, 
               " Lots=", DoubleToStr(lots_oldest, 2), " P/L=$", DoubleToStr(lowest_level_profit, 2));
         result2 = OrderClose(lowest_level_ticket, lots_oldest, close_price_oldest, 3, clrOrange);
      }
      
      if(result1 && result2)
      {
         string percent_str = DoubleToStr(net_result/base_amount*100, 1);
         UpdateStatus("DD: L" + IntegerToString(highest_level) + "+L" + IntegerToString(lowest_level) + 
                     " = $" + DoubleToStr(net_result, 2) + " (" + percent_str + "%)");
         DisplayProfitOnChart("DD REDUCER", net_result, (Bid + Ask) / 2);
         Print("DD Reducer SUCCESS: Net profit $", DoubleToStr(net_result, 2), 
               " (", percent_str, "% of base)");
         
         // OPTIMIZATION: Invalidate cache after DD reducer
         InvalidateCache();
      }
      else if(result1 || result2)
      {
         UpdateStatus("DD Reducer: Partial close - check log");
         Print("DD Reducer WARNING: Only one order closed successfully");
         // OPTIMIZATION: Invalidate cache after partial close
         InvalidateCache();
      }
   }
   else if(net_result > 0 && !threshold_met)
   {
      if(DDReducerDebug)
      {
         Print("DD Reducer: Threshold NOT met - need $", DoubleToStr(required_profit - net_result, 2), 
               " more profit");
      }
   }
}

//+------------------------------------------------------------------+
//| Get Order Level from Comment                                     |
//+------------------------------------------------------------------+
int GetOrderLevel(int ticket)
{
   if(OrderSelect(ticket, SELECT_BY_TICKET))
   {
      string comment = OrderComment();
      
      // Look for "L" followed by a number in format "Buy L1" or "Sell L1"
      int pos = StringFind(comment, " L");
      if(pos >= 0)
      {
         string remaining = StringSubstr(comment, pos + 2); // Skip " L"
         string level_str = "";
         
         // Extract digits
         for(int i = 0; i < StringLen(remaining); i++)
         {
            ushort char_code = StringGetCharacter(remaining, i);
            if(char_code >= '0' && char_code <= '9')
            {
               level_str += ShortToString(char_code);
            }
            else
            {
               break; // Stop at first non-digit
            }
         }
         
         if(StringLen(level_str) > 0)
         {
            int level = (int)StringToInteger(level_str);
            if(level > 0) return level;
         }
      }
      
      // If comment parsing fails, log it
      if(DDReducerDebug)
      {
         Print("WARNING: Could not parse level from comment: '", comment, "'");
      }
   }
   return 1; // Default to level 1 if not found
}

//+------------------------------------------------------------------+
//| Update Drawdown                                                  |
//+------------------------------------------------------------------+
void UpdateDrawdown()
{
   double current_equity = AccountEquity();
   
   if(current_equity > PeakBalance)
   {
      PeakBalance = current_equity;
   }
   
   double current_drawdown = (PeakBalance - current_equity) / PeakBalance * 100;
   
   if(current_drawdown > MaxDrawdown)
   {
      MaxDrawdown = current_drawdown;
   }
}

//+------------------------------------------------------------------+
//| Update Lines on Chart                                            |
//+------------------------------------------------------------------+
void UpdateLines()
{
   DeleteLines();
   
   // OPTIMIZATION: Use cached values
   UpdateCache();
   
   // Draw TP lines with dynamic TP
   if(cache.buy_total_lots > 0 && TPPoints > 0)
   {
      double current_tp_points = TPPoints;
      string tp_label = "Buy TP: ";
      
      if(TPReductionEnabled && cache.buy_count >= TPReductionPositions)
      {
         current_tp_points = ReducedTP;
         tp_label = "Buy TP (Reduced): ";
      }
      
      double buy_tp = cache.buy_avg_price + current_tp_points * Point;
      DrawHorizontalLine("BuyTPLine", buy_tp, TPColor, 2, tp_label + DoubleToStr(buy_tp, Digits) + " (" + DoubleToStr(current_tp_points, 0) + " pts)");
   }
   
   if(cache.sell_total_lots > 0 && TPPoints > 0)
   {
      double current_tp_points = TPPoints;
      string tp_label = "Sell TP: ";
      
      if(TPReductionEnabled && cache.sell_count >= TPReductionPositions)
      {
         current_tp_points = ReducedTP;
         tp_label = "Sell TP (Reduced): ";
      }
      
      double sell_tp = cache.sell_avg_price - current_tp_points * Point;
      DrawHorizontalLine("SellTPLine", sell_tp, TPColor, 2, tp_label + DoubleToStr(sell_tp, Digits) + " (" + DoubleToStr(current_tp_points, 0) + " pts)");
   }
   
   // Draw Breakeven lines
   if(cache.buy_total_lots > 0)
   {
      DrawHorizontalLine("BuyBELine", cache.buy_avg_price, BEColor, 1, "Buy BE: " + DoubleToStr(cache.buy_avg_price, Digits));
   }
   
   if(cache.sell_total_lots > 0)
   {
      DrawHorizontalLine("SellBELine", cache.sell_avg_price, BEColor, 1, "Sell BE: " + DoubleToStr(cache.sell_avg_price, Digits));
   }
}

//+------------------------------------------------------------------+
//| Draw Horizontal Line                                             |
//+------------------------------------------------------------------+
void DrawHorizontalLine(string name, double price, color line_color, int width, string description)
{
   ObjectCreate(name, OBJ_HLINE, 0, 0, price);
   ObjectSet(name, OBJPROP_COLOR, line_color);
   ObjectSet(name, OBJPROP_WIDTH, width);
   ObjectSet(name, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetText(name, description, 8);
}

//+------------------------------------------------------------------+
//| Delete Lines                                                     |
//+------------------------------------------------------------------+
void DeleteLines()
{
   ObjectDelete("BuyTPLine");
   ObjectDelete("SellTPLine");
   ObjectDelete("BuyBELine");
   ObjectDelete("SellBELine");
}

//+------------------------------------------------------------------+
//| Display Profit On Chart                                          |
//+------------------------------------------------------------------+
void DisplayProfitOnChart(string type, double profit, double price)
{
   // Create unique name for the text object
   string obj_name = "ProfitLabel_" + TimeToStr(TimeCurrent(), TIME_DATE|TIME_SECONDS);
   
   // Determine color based on profit/loss
   color text_color = (profit >= 0) ? clrLime : clrRed;
   
   // Format profit string
   string profit_text = type + ": " + (profit >= 0 ? "+" : "") + DoubleToStr(profit, 2) + " " + AccountCurrency();
   
   // Create text object on chart
   ObjectCreate(obj_name, OBJ_TEXT, 0, TimeCurrent(), price);
   ObjectSetText(obj_name, profit_text, 12, "Arial Bold", text_color);
   ObjectSet(obj_name, OBJPROP_ANCHOR, ANCHOR_LEFT);
   
   // Also create an arrow to mark the spot
   string arrow_name = "ProfitArrow_" + TimeToStr(TimeCurrent(), TIME_DATE|TIME_SECONDS);
   ObjectCreate(arrow_name, OBJ_ARROW, 0, TimeCurrent(), price);
   ObjectSet(arrow_name, OBJPROP_ARROWCODE, 3);
   ObjectSet(arrow_name, OBJPROP_COLOR, text_color);
   ObjectSet(arrow_name, OBJPROP_WIDTH, 3);
   
   // Store object names for cleanup
   AddToCleanupList(obj_name);
   AddToCleanupList(arrow_name);
   
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Add Object to Cleanup List                                       |
//+------------------------------------------------------------------+
void AddToCleanupList(string obj_name)
{
   // Find empty slot in PanelObjects array
   for(int i = 0; i < ArraySize(PanelObjects); i++)
   {
      if(PanelObjects[i] == "")
      {
         PanelObjects[i] = obj_name;
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| Initialize Panel Objects Array                                   |
//+------------------------------------------------------------------+
void InitializePanelObjects()
{
   int index = 0;
   PanelObjects[index++] = "MainPanel";
   PanelObjects[index++] = "MinimizeButton";
   PanelObjects[index++] = "ThemeButton";
   PanelObjects[index++] = "StrategyToggleButton";
   PanelObjects[index++] = "StrategyInfoLabel";
   PanelObjects[index++] = "LotSizeLabel";
   PanelObjects[index++] = "LotSizeEdit";
   PanelObjects[index++] = "LotPreset001";
   PanelObjects[index++] = "LotPreset01";
   PanelObjects[index++] = "LotPreset1";
   PanelObjects[index++] = "EffectiveLotLabel";
   PanelObjects[index++] = "TPLabel";
   PanelObjects[index++] = "TPEdit";
   PanelObjects[index++] = "TPPreset100";
   PanelObjects[index++] = "TPPreset300";
   PanelObjects[index++] = "TPPreset500";
   PanelObjects[index++] = "TPReductionButton";
   PanelObjects[index++] = "DistanceLabel";
   PanelObjects[index++] = "DistanceEdit";
   PanelObjects[index++] = "MultiplierLabel";
   PanelObjects[index++] = "MultiplierEdit";
   PanelObjects[index++] = "DDToggleButton";
   PanelObjects[index++] = "DDPercentLabel";
   PanelObjects[index++] = "DDPercentEdit";
   PanelObjects[index++] = "OrderLevelLabel";
   PanelObjects[index++] = "OrderLevelEdit";
   PanelObjects[index++] = "Level6Button";
   PanelObjects[index++] = "Level7Button";
   PanelObjects[index++] = "Level8Button";
   PanelObjects[index++] = "MoneyMgmtButton";
   PanelObjects[index++] = "AutoTradeButton";
   PanelObjects[index++] = "BuyButton";
   PanelObjects[index++] = "SellButton";
   PanelObjects[index++] = "EmergencyCloseButton";
   PanelObjects[index++] = "CloseBuyButton";
   PanelObjects[index++] = "CloseSellButton";
   PanelObjects[index++] = "PauseBuyButton";
   PanelObjects[index++] = "PauseSellButton";
   PanelObjects[index++] = "StatusLabel";
   PanelObjects[index++] = "TPIndicatorLabel";
   PanelObjects[index++] = "InfoLabel";
   PanelObjects[index++] = "TotalProfitLabel";
   PanelObjects[index++] = "BuyProfitLabel";
   PanelObjects[index++] = "SellProfitLabel";
   PanelObjects[index++] = "AvgBuyLabel";
   PanelObjects[index++] = "AvgSellLabel";
   PanelObjects[index++] = "CurrentTPLabel";
   PanelObjects[index++] = "NextDCALabel";
   PanelObjects[index++] = "DrawdownLabel";
   PanelObjects[index++] = "TradesLabel";
   PanelObjects[index++] = "DDStatusLabel";
   PanelObjects[index++] = "AutoTradeLabel";
   PanelObjects[index++] = "BBRSILabel";
   PanelObjects[index++] = "MoneyMgmtLabel";
   PanelObjects[index++] = "NextLevelsLabel";
   PanelObjects[index++] = "ResetLevelsButton";
   
   // Initialize remaining array elements to empty
   for(int i = index; i < 120; i++)
   {
      PanelObjects[i] = "";
   }
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Create Trading Panel (reduced recreation)          |
//+------------------------------------------------------------------+
void CreateTradingPanel()
{
   // OPTIMIZATION: Only recreate if needed
   if(!panel_needs_full_refresh && ObjectFind("MainPanel") >= 0)
   {
      return; // Panel exists and doesn't need full refresh
   }
   
   // Save current values before recreating panel
   SaveCurrentValues();
   
   DeleteAllObjects(); // Clean slate
   
   color bgColor = DarkTheme ? clrDarkSlateGray : clrLightGray;
   color textColor = DarkTheme ? clrWhite : clrBlack;
   color buttonColor = DarkTheme ? clrDimGray : clrSilver;
   
   int displayHeight = PanelMinimized ? 80 : 920;  // Updated height
   
   // Main Panel Background (draggable)
   CreateRectangleLabel("MainPanel", PanelX, PanelY, PanelWidth, displayHeight, bgColor, textColor, 2);
   ObjectSet("MainPanel", OBJPROP_SELECTABLE, true);
   
   int x = PanelX + 10;
   int y = PanelY + 10;
   
   // Header buttons
   CreateButton("MinimizeButton", x + PanelWidth - 80, y, 30, 25, PanelMinimized ? "+" : "-", buttonColor, textColor);
   CreateButton("ThemeButton", x + PanelWidth - 45, y, 30, 25, DarkTheme ? "L" : "D", buttonColor, textColor);
   y += 35;
   
   if(PanelMinimized)
   {
      CreateLabel("StatusLabel", x, y, "Panel Minimized - Click + to expand", textColor, 10);
      panel_needs_full_refresh = false; // Reset flag
      ChartRedraw();
      return;
   }
   
   // Strategy Toggle Button (NEW)
   color strategy_color = (CurrentStrategy == STRATEGY_DCA_GRID) ? clrDarkGreen : clrDarkBlue;
   CreateButton("StrategyToggleButton", x, y, 280, 30, GetStrategyName(), strategy_color, clrWhite);
   y += 35;
   
   // Strategy Info Display
   string strategy_info = "";
   if(CurrentStrategy == STRATEGY_DCA_GRID)
      strategy_info = "DCA Grid: TP=" + DoubleToStr(TPPoints, 0) + " DCA=" + DoubleToStr(DCADistance, 0) + " Max=" + IntegerToString(MaxTotalPositions);
   else
      strategy_info = "No DCA: TP=" + DoubleToStr(TPPoints, 0) + " SL=" + DoubleToStr(SLPoints, 0) + " Max=2";
   CreateLabel("StrategyInfoLabel", x, y, strategy_info, clrYellow, 9);
   y += 25;
   
   // Lot Size Section
   CreateLabel("LotSizeLabel", x, y, "Lot Size:", textColor, 10);
   CreateEdit("LotSizeEdit", x + 80, y - 3, 80, 22, DoubleToStr(LotSize, 2));
   if(MoneyManagementEnabled)
   {
      ObjectSet("LotSizeEdit", OBJPROP_BGCOLOR, clrGray);
      ObjectSet("LotSizeEdit", OBJPROP_READONLY, true);
   }
   CreateButton("LotPreset001", x + 165, y - 3, 40, 22, "0.01", buttonColor, textColor);
   CreateButton("LotPreset01", x + 210, y - 3, 35, 22, "0.1", buttonColor, textColor);
   CreateButton("LotPreset1", x + 250, y - 3, 30, 22, "1", buttonColor, textColor);
   y += 30;
   
   // Money Management Info
   if(MoneyManagementEnabled)
   {
      double effectiveLot = GetBaseLotSize();
      CreateLabel("EffectiveLotLabel", x, y, "MM Lot: " + DoubleToStr(effectiveLot, 2) + 
                 " (Bal: $" + DoubleToStr(AccountBalance(), 0) + ")", clrLime, 9);
      y += 25;
   }
   else
   {
      CreateLabel("EffectiveLotLabel", x, y, "Manual Lot Size Active", textColor, 9);
      y += 25;
   }
   
   // TP Section with reduction toggle
   CreateLabel("TPLabel", x, y, "TP:", textColor, 10);
   CreateEdit("TPEdit", x + 80, y - 3, 80, 22, DoubleToStr(TPPoints, 0));
   CreateButton("TPPreset100", x + 165, y - 3, 35, 22, "100", buttonColor, textColor);
   CreateButton("TPPreset300", x + 205, y - 3, 35, 22, "300", buttonColor, textColor);
   CreateButton("TPPreset500", x + 245, y - 3, 35, 22, "500", buttonColor, textColor);
   y += 30;
   
   // TP Reduction toggle
   CreateButton("TPReductionButton", x, y, 280, 22, 
               TPReductionEnabled ? "TP Reduction: ON (@" + IntegerToString(TPReductionPositions) + " pos → " + DoubleToStr(ReducedTP, 0) + " pts)" : "TP Reduction: OFF", 
               TPReductionEnabled ? clrDarkGreen : clrGray, clrWhite);
   y += 30;
   
   // Distance and Multiplier
   CreateLabel("DistanceLabel", x, y, "DCA:", textColor, 10);
   CreateEdit("DistanceEdit", x + 80, y - 3, 80, 22, DoubleToStr(DCADistance, 0));
   y += 35;
   
   CreateLabel("MultiplierLabel", x, y, "Multiplier:", textColor, 10);
   CreateEdit("MultiplierEdit", x + 80, y - 3, 80, 22, DoubleToStr(Multiplier, 2));
   y += 45;
   
   // Drawdown Reducer Section
   CreateButton("DDToggleButton", x, y, 180, 25, DrawdownReducerEnabled ? "DD Reducer: ON" : "DD Reducer: OFF", 
               DrawdownReducerEnabled ? clrDarkGreen : clrDarkRed, clrWhite);
   y += 35;
   
   CreateLabel("DDPercentLabel", x, y, "DD %:", textColor, 10);
   CreateEdit("DDPercentEdit", x + 80, y - 3, 80, 22, DoubleToStr(DDPercentThreshold, 1));
   y += 30;
   
   CreateLabel("OrderLevelLabel", x, y, "Close Level:", textColor, 10);
   CreateEdit("OrderLevelEdit", x + 80, y - 3, 50, 22, IntegerToString(TargetOrderLevel));
   CreateButton("Level6Button", x + 135, y - 3, 30, 22, "6th", buttonColor, textColor);
   CreateButton("Level7Button", x + 170, y - 3, 30, 22, "7th", buttonColor, textColor);
   CreateButton("Level8Button", x + 205, y - 3, 30, 22, "8th", buttonColor, textColor);
   y += 35;
   
   // Money Management Button
   CreateButton("MoneyMgmtButton", x, y, 280, 30, 
               MoneyManagementEnabled ? "Money Mgmt: ON ($" + DoubleToStr(BalancePerLot, 0) + "/0.01)" : "Money Mgmt: OFF", 
               MoneyManagementEnabled ? clrDarkGreen : clrDarkRed, clrWhite);
   y += 40;
   
   // Auto Trade Button
   CreateButton("AutoTradeButton", x, y, 280, 35, 
               AutoTradeEnabled ? "AUTO TRADE: ON" : "AUTO TRADE: OFF", 
               AutoTradeEnabled ? clrDarkGreen : clrDarkRed, clrWhite);
   y += 45;
   
   // Trading Buttons
   CreateButton("BuyButton", x, y, 90, 35, "BUY", clrDarkGreen, clrWhite);
   CreateButton("SellButton", x + 95, y, 90, 35, "SELL", clrDarkRed, clrWhite);
   CreateButton("EmergencyCloseButton", x + 190, y, 85, 35, "STOP", clrDarkRed, clrYellow);
   y += 45;
   
   // Close Buttons
   CreateButton("CloseBuyButton", x, y, 90, 30, "CL B", clrOrange, clrWhite);
   CreateButton("CloseSellButton", x + 95, y, 90, 30, "CL S", clrOrange, clrWhite);
   y += 40;
   
   // Pause Buttons
   CreateButton("PauseBuyButton", x, y, 90, 30, BuyPaused ? "Resume B" : "Pause B", 
               BuyPaused ? clrDarkRed : clrGray, clrWhite);
   CreateButton("PauseSellButton", x + 95, y, 90, 30, SellPaused ? "Resume S" : "Pause S", 
               SellPaused ? clrDarkRed : clrGray, clrWhite);
   y += 45;
   
   // Information Display
   CreateLabel("StatusLabel", x, y, "Status: Ready", clrLime, 10);
   y += 25;
   
   // ACTIVE TP INDICATOR - Shows when TP is reduced
   CreateLabel("TPIndicatorLabel", x, y, "", clrOrange, 10);
   y += 25;
   
   CreateLabel("InfoLabel", x, y, "Buy: 0 | Sell: 0", textColor, 10);
   y += 25;
   CreateLabel("TotalProfitLabel", x, y, "Total P&L: $0.00", textColor, 10);
   y += 20;
   CreateLabel("BuyProfitLabel", x, y, "Buy P&L: $0.00", textColor, 9);
   y += 20;
   CreateLabel("SellProfitLabel", x, y, "Sell P&L: $0.00", textColor, 9);
   y += 25;
   CreateLabel("AvgBuyLabel", x, y, "Avg Buy: 0.00000", textColor, 9);
   y += 20;
   CreateLabel("AvgSellLabel", x, y, "Avg Sell: 0.00000", textColor, 9);
   y += 20;
   CreateLabel("CurrentTPLabel", x, y, "Current TP: " + DoubleToStr(TPPoints, 0) + " points", textColor, 9);
   y += 25;
   CreateLabel("NextDCALabel", x, y, "Next DCA: - pips", textColor, 9);
   y += 20;
   CreateLabel("DrawdownLabel", x, y, "Max DD: 0.00%", textColor, 9);
   y += 20;
   CreateLabel("TradesLabel", x, y, "Total Trades: 0", textColor, 9);
   y += 20;
   CreateLabel("DDStatusLabel", x, y, "DD Status: Inactive", textColor, 9);
   y += 20;
   CreateLabel("AutoTradeLabel", x, y, "Auto: " + (AutoTradeEnabled ? "ON" : "OFF"), textColor, 9);
   y += 20;
   CreateLabel("BBRSILabel", x, y, "BB/RSI: Waiting...", textColor, 9);
   y += 20;
   CreateLabel("MoneyMgmtLabel", x, y, "MM: " + (MoneyManagementEnabled ? "ON" : "OFF"), textColor, 9);
   y += 20;
   CreateLabel("NextLevelsLabel", x, y, "Next: Buy L" + IntegerToString(NextBuyLevel) + " | Sell L" + IntegerToString(NextSellLevel), clrYellow, 9);
   y += 25;
   
   // Reset Levels Button
   CreateButton("ResetLevelsButton", x, y, 280, 25, "Reset Level Counters (L" + IntegerToString(NextBuyLevel) + "/L" + IntegerToString(NextSellLevel) + " → L1/L1)", clrMaroon, clrWhite);
   
   panel_needs_full_refresh = false; // Reset flag
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Get Object Text                                                  |
//+------------------------------------------------------------------+
string ObjectGetText(string name)
{
   return ObjectDescription(name);
}

//+------------------------------------------------------------------+
//| Save Current Values Before Panel Recreation                      |
//+------------------------------------------------------------------+
void SaveCurrentValues()
{
   // Only save values from edit boxes if they exist
   if(ObjectFind("LotSizeEdit") >= 0 && !MoneyManagementEnabled)  // Don't save if MM is active
   {
      string lotStr = ObjectGetText("LotSizeEdit");
      if(StringLen(lotStr) > 0)
         LotSize = StrToDouble(lotStr);
   }
   
   if(ObjectFind("TPEdit") >= 0)
   {
      string tpStr = ObjectGetText("TPEdit");
      if(StringLen(tpStr) > 0)
         TPPoints = StrToDouble(tpStr);
   }
   
   if(ObjectFind("DistanceEdit") >= 0)
   {
      string distStr = ObjectGetText("DistanceEdit");
      if(StringLen(distStr) > 0)
         DCADistance = StrToDouble(distStr);
   }
   
   if(ObjectFind("MultiplierEdit") >= 0)
   {
      string multStr = ObjectGetText("MultiplierEdit");
      if(StringLen(multStr) > 0)
         Multiplier = StrToDouble(multStr);
   }
   
   if(ObjectFind("DDPercentEdit") >= 0)
   {
      string ddStr = ObjectGetText("DDPercentEdit");
      if(StringLen(ddStr) > 0)
         DDPercentThreshold = StrToDouble(ddStr);
   }
   
   if(ObjectFind("OrderLevelEdit") >= 0)
   {
      string levelStr = ObjectGetText("OrderLevelEdit");
      if(StringLen(levelStr) > 0)
         TargetOrderLevel = (int)StrToDouble(levelStr);
   }
   
   // Validate lot size
   double min_lot = MarketInfo(Symbol(), MODE_MINLOT);
   double max_lot = MarketInfo(Symbol(), MODE_MAXLOT);
   double lot_step = MarketInfo(Symbol(), MODE_LOTSTEP);
   
   if(LotSize < min_lot) LotSize = min_lot;
   if(LotSize > max_lot) LotSize = max_lot;
   LotSize = NormalizeDouble(LotSize / lot_step, 0) * lot_step;
}

//+------------------------------------------------------------------+
//| Create Label                                                     |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int font_size)
{
   ObjectCreate(name, OBJ_LABEL, 0, 0, 0);
   ObjectSet(name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSet(name, OBJPROP_XDISTANCE, x);
   ObjectSet(name, OBJPROP_YDISTANCE, y);
   ObjectSet(name, OBJPROP_COLOR, clr);
   ObjectSetText(name, text, font_size, "Arial", clr);
}

//+------------------------------------------------------------------+
//| Create Edit Box                                                  |
//+------------------------------------------------------------------+
void CreateEdit(string name, int x, int y, int width, int height, string text)
{
   ObjectCreate(name, OBJ_EDIT, 0, 0, 0);
   ObjectSet(name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSet(name, OBJPROP_XDISTANCE, x);
   ObjectSet(name, OBJPROP_YDISTANCE, y);
   ObjectSet(name, OBJPROP_XSIZE, width);
   ObjectSet(name, OBJPROP_YSIZE, height);
   ObjectSet(name, OBJPROP_BGCOLOR, clrWhite);
   ObjectSet(name, OBJPROP_COLOR, clrBlack);
   ObjectSet(name, OBJPROP_BORDER_COLOR, clrBlack);
   ObjectSetText(name, text, 9, "Arial", clrBlack);
}

//+------------------------------------------------------------------+
//| Create Button                                                    |
//+------------------------------------------------------------------+
void CreateButton(string name, int x, int y, int width, int height, string text, color bg_color, color text_color)
{
   ObjectCreate(name, OBJ_BUTTON, 0, 0, 0);
   ObjectSet(name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSet(name, OBJPROP_XDISTANCE, x);
   ObjectSet(name, OBJPROP_YDISTANCE, y);
   ObjectSet(name, OBJPROP_XSIZE, width);
   ObjectSet(name, OBJPROP_YSIZE, height);
   ObjectSet(name, OBJPROP_BGCOLOR, bg_color);
   ObjectSet(name, OBJPROP_COLOR, text_color);
   ObjectSetText(name, text, 9, "Arial", text_color);
}

//+------------------------------------------------------------------+
//| Create Rectangle Label                                           |
//+------------------------------------------------------------------+
void CreateRectangleLabel(string name, int x, int y, int width, int height, color bg_color, color border_color, int border_width)
{
   ObjectCreate(name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSet(name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSet(name, OBJPROP_XDISTANCE, x);
   ObjectSet(name, OBJPROP_YDISTANCE, y);
   ObjectSet(name, OBJPROP_XSIZE, width);
   ObjectSet(name, OBJPROP_YSIZE, height);
   ObjectSet(name, OBJPROP_BGCOLOR, bg_color);
   ObjectSet(name, OBJPROP_BORDER_COLOR, border_color);
   ObjectSet(name, OBJPROP_WIDTH, border_width);
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Handle Button Clicks (reduced panel recreation)    |
//+------------------------------------------------------------------+
void HandleButtonClick(string clicked_object)
{
   // Save values before processing button click
   SaveCurrentValues();
   
   if(clicked_object == "StrategyToggleButton")
   {
      // Toggle strategy
      if(CurrentStrategy == STRATEGY_DCA_GRID)
         CurrentStrategy = STRATEGY_NO_DCA_SL;
      else
         CurrentStrategy = STRATEGY_DCA_GRID;
      
      // Reinitialize parameters for new strategy
      InitializeStrategyParameters();
      SaveRuntimeValues();
      
      // Force panel refresh
      panel_needs_full_refresh = true;
      CreateTradingPanel();
      
      UpdateStatus("Switched to " + GetStrategyName());
      Print("*** STRATEGY CHANGED TO: ", GetStrategyName(), " ***");
   }
   else if(clicked_object == "MinimizeButton")
   {
      PanelMinimized = !PanelMinimized;
      SaveRuntimeValues();
      panel_needs_full_refresh = true; // Force refresh for minimize
      CreateTradingPanel();
   }
   else if(clicked_object == "ThemeButton")
   {
      DarkTheme = !DarkTheme;
      SaveRuntimeValues();
      panel_needs_full_refresh = true; // Force refresh for theme change
      CreateTradingPanel();
   }
   else if(clicked_object == "DDToggleButton")
   {
      DrawdownReducerEnabled = !DrawdownReducerEnabled;
      SaveRuntimeValues();
      // OPTIMIZATION: Only update button text instead of full recreation
      UpdateButtonText("DDToggleButton", DrawdownReducerEnabled ? "DD Reducer: ON" : "DD Reducer: OFF", 
                      DrawdownReducerEnabled ? clrDarkGreen : clrDarkRed);
   }
   else if(clicked_object == "TPReductionButton")
   {
      TPReductionEnabled = !TPReductionEnabled;
      SaveRuntimeValues();
      // OPTIMIZATION: Only update button text
      string button_text = TPReductionEnabled ? "TP Reduction: ON (@" + IntegerToString(TPReductionPositions) + " pos → " + DoubleToStr(ReducedTP, 0) + " pts)" : "TP Reduction: OFF";
      UpdateButtonText("TPReductionButton", button_text, TPReductionEnabled ? clrDarkGreen : clrGray);
      
      if(TPReductionEnabled)
         UpdateStatus("TP Reduction ON: " + IntegerToString(TPReductionPositions) + " pos → " + DoubleToStr(ReducedTP, 0) + " pts");
      else
         UpdateStatus("TP Reduction OFF - Normal TP active");
   }
   else if(clicked_object == "MoneyMgmtButton")
   {
      MoneyManagementEnabled = !MoneyManagementEnabled;
      SaveRuntimeValues();
      // OPTIMIZATION: Only update button text
      string button_text = MoneyManagementEnabled ? "Money Mgmt: ON ($" + DoubleToStr(BalancePerLot, 0) + "/0.01)" : "Money Mgmt: OFF";
      UpdateButtonText("MoneyMgmtButton", button_text, MoneyManagementEnabled ? clrDarkGreen : clrDarkRed);
      
      if(MoneyManagementEnabled)
      {
         double effectiveLot = GetBaseLotSize();
         UpdateStatus("MM ON: " + DoubleToStr(AccountBalance(), 0) + "/" + DoubleToStr(BalancePerLot, 0) + 
                     " = " + DoubleToStr(effectiveLot, 2) + " lot");
         // Update lot size edit box to read-only
         ObjectSet("LotSizeEdit", OBJPROP_BGCOLOR, clrGray);
         ObjectSet("LotSizeEdit", OBJPROP_READONLY, true);
      }
      else
      {
         UpdateStatus("Money Management DISABLED");
         // Update lot size edit box to editable
         ObjectSet("LotSizeEdit", OBJPROP_BGCOLOR, clrWhite);
         ObjectSet("LotSizeEdit", OBJPROP_READONLY, false);
      }
   }
   else if(clicked_object == "AutoTradeButton")
   {
      AutoTradeEnabled = !AutoTradeEnabled;
      SaveRuntimeValues();
      // OPTIMIZATION: Only update button text
      UpdateButtonText("AutoTradeButton", AutoTradeEnabled ? "AUTO TRADE: ON" : "AUTO TRADE: OFF", 
                      AutoTradeEnabled ? clrDarkGreen : clrDarkRed);
      
      if(AutoTradeEnabled)
         UpdateStatus("Auto Trade ENABLED - Monitoring BB/RSI");
      else
         UpdateStatus("Auto Trade DISABLED");
   }
   else if(clicked_object == "BuyButton")
   {
      Print(">>> BUY BUTTON CLICKED <<<");
      UpdateCache(); // Ensure fresh data
      
      if(BuyPaused)
      {
         UpdateStatus("Buy orders are paused");
      }
      else if(cache.buy_count >= MaxDCALevels)
      {
         UpdateStatus("Max Buy levels reached (" + IntegerToString(cache.buy_count) + "/" + IntegerToString(MaxDCALevels) + ")");
      }
      else if(cache.total_positions >= MaxTotalPositions)
      {
         UpdateStatus("Max total positions reached (" + IntegerToString(cache.total_positions) + "/" + IntegerToString(MaxTotalPositions) + ")");
      }
      else
      {
         OpenBuyOrder();
      }
   }
   else if(clicked_object == "SellButton")
   {
      Print(">>> SELL BUTTON CLICKED <<<");
      UpdateCache(); // Ensure fresh data
      
      if(SellPaused)
      {
         UpdateStatus("Sell orders are paused");
      }
      else if(cache.sell_count >= MaxDCALevels)
      {
         UpdateStatus("Max Sell levels reached (" + IntegerToString(cache.sell_count) + "/" + IntegerToString(MaxDCALevels) + ")");
      }
      else if(cache.total_positions >= MaxTotalPositions)
      {
         UpdateStatus("Max total positions reached (" + IntegerToString(cache.total_positions) + "/" + IntegerToString(MaxTotalPositions) + ")");
      }
      else
      {
         OpenSellOrder();
      }
   }
   else if(clicked_object == "EmergencyCloseButton")
   {
      Print(">>> EMERGENCY CLOSE BUTTON CLICKED <<<");
      EmergencyCloseAll();
   }
   else if(clicked_object == "CloseBuyButton")
   {
      Print(">>> CLOSE BUY BUTTON CLICKED <<<");
      CloseAllBuyOrders();
   }
   else if(clicked_object == "CloseSellButton")
   {
      Print(">>> CLOSE SELL BUTTON CLICKED <<<");
      CloseAllSellOrders();
   }
   else if(clicked_object == "PauseBuyButton")
   {
      BuyPaused = !BuyPaused;
      SaveRuntimeValues();
      // OPTIMIZATION: Only update button text
      UpdateButtonText("PauseBuyButton", BuyPaused ? "Resume B" : "Pause B", 
                      BuyPaused ? clrDarkRed : clrGray);
      UpdateStatus(BuyPaused ? "Buy orders PAUSED" : "Buy orders RESUMED");
   }
   else if(clicked_object == "PauseSellButton")
   {
      SellPaused = !SellPaused;
      SaveRuntimeValues();
      // OPTIMIZATION: Only update button text
      UpdateButtonText("PauseSellButton", SellPaused ? "Resume S" : "Pause S", 
                      SellPaused ? clrDarkRed : clrGray);
      UpdateStatus(SellPaused ? "Sell orders PAUSED" : "Sell orders RESUMED");
   }
   // Lot Size Presets
   else if(clicked_object == "LotPreset001")
   {
      if(!MoneyManagementEnabled)
      {
         LotSize = 0.01;
         ObjectSetText("LotSizeEdit", "0.01", 9, "Arial", clrBlack);
      }
      else
      {
         UpdateStatus("Cannot change lot size - Money Management is ON");
      }
   }
   else if(clicked_object == "LotPreset01")
   {
      if(!MoneyManagementEnabled)
      {
         LotSize = 0.1;
         ObjectSetText("LotSizeEdit", "0.1", 9, "Arial", clrBlack);
      }
      else
      {
         UpdateStatus("Cannot change lot size - Money Management is ON");
      }
   }
   else if(clicked_object == "LotPreset1")
   {
      if(!MoneyManagementEnabled)
      {
         LotSize = 1.0;
         ObjectSetText("LotSizeEdit", "1.0", 9, "Arial", clrBlack);
      }
      else
      {
         UpdateStatus("Cannot change lot size - Money Management is ON");
      }
   }
   // TP Presets
   else if(clicked_object == "TPPreset100")
   {
      TPPoints = 100;
      ObjectSetText("TPEdit", "100", 9, "Arial", clrBlack);
   }
   else if(clicked_object == "TPPreset300")
   {
      TPPoints = 300;
      ObjectSetText("TPEdit", "300", 9, "Arial", clrBlack);
   }
   else if(clicked_object == "TPPreset500")
   {
      TPPoints = 500;
      ObjectSetText("TPEdit", "500", 9, "Arial", clrBlack);
   }
   // Order Level Presets
   else if(clicked_object == "Level6Button")
   {
      TargetOrderLevel = 6;
      ObjectSetText("OrderLevelEdit", "6", 9, "Arial", clrBlack);
   }
   else if(clicked_object == "Level7Button")
   {
      TargetOrderLevel = 7;
      ObjectSetText("OrderLevelEdit", "7", 9, "Arial", clrBlack);
   }
   else if(clicked_object == "Level8Button")
   {
      TargetOrderLevel = 8;
      ObjectSetText("OrderLevelEdit", "8", 9, "Arial", clrBlack);
   }
   else if(clicked_object == "ResetLevelsButton")
   {
      // Confirm reset with user
      int result = MessageBox("Reset level counters to L1?\n\nBuy: L" + IntegerToString(NextBuyLevel) + " → L1\nSell: L" + IntegerToString(NextSellLevel) + " → L1\n\nThis action cannot be undone!", 
                             "Reset Level Counters", MB_YESNO | MB_ICONQUESTION);
      if(result == IDYES)
      {
         NextBuyLevel = 1;
         NextSellLevel = 1;
         SaveLevelCounters();
         UpdateStatus("Level counters reset to L1");
         // OPTIMIZATION: Only update the relevant label
         ObjectSetText("NextLevelsLabel", "Next: Buy L1 | Sell L1", clrYellow);
         ObjectSetText("ResetLevelsButton", "Reset Level Counters (L1/L1 → L1/L1)", clrMaroon);
      }
   }
   
   // OPTIMIZATION: Single chart redraw at the end
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Update Button Text Without Recreation              |
//+------------------------------------------------------------------+
void UpdateButtonText(string button_name, string new_text, color new_color)
{
   if(ObjectFind(button_name) >= 0)
   {
      ObjectSetText(button_name, new_text, 9, "Arial", clrWhite);
      ObjectSet(button_name, OBJPROP_BGCOLOR, new_color);
   }
}

//+------------------------------------------------------------------+
//| Handle Panel Drag                                                |
//+------------------------------------------------------------------+
void HandlePanelDrag(string object_name)
{
   if(object_name == "MainPanel")
   {
      // Save current values before recreating panel
      SaveCurrentValues();
      
      PanelX = (int)ObjectGet("MainPanel", OBJPROP_XDISTANCE);
      PanelY = (int)ObjectGet("MainPanel", OBJPROP_YDISTANCE);
      panel_needs_full_refresh = true; // Force refresh after drag
      CreateTradingPanel(); // Recreate at new position
   }
}

//+------------------------------------------------------------------+
//| OPTIMIZATION: Update Panel Information (with change detection)   |
//+------------------------------------------------------------------+
void UpdatePanelOptimized()
{
   if(PanelMinimized) return;
   
   // OPTIMIZATION: Update cache first
   UpdateCache();
   
   color textColor = DarkTheme ? clrWhite : clrBlack;
   
   // OPTIMIZATION: Only update changed values using cached strings
   
   // Update TP Indicator (always check as it depends on position counts)
   if(TPReductionEnabled)
   {
      string tp_indicator = "";
      color indicator_color = clrNONE;
      
      if(cache.buy_count >= TPReductionPositions && cache.sell_count >= TPReductionPositions)
      {
         tp_indicator = "⚠ BOTH TP REDUCED: " + DoubleToStr(ReducedTP, 0) + " pts ⚠";
         indicator_color = clrOrange;
      }
      else if(cache.buy_count >= TPReductionPositions)
      {
         tp_indicator = "⚠ BUY TP REDUCED: " + DoubleToStr(ReducedTP, 0) + " pts ⚠";
         indicator_color = clrOrange;
      }
      else if(cache.sell_count >= TPReductionPositions)
      {
         tp_indicator = "⚠ SELL TP REDUCED: " + DoubleToStr(ReducedTP, 0) + " pts ⚠";
         indicator_color = clrOrange;
      }
      
      if(indicator_color != clrNONE)
      {
         ObjectSetText("TPIndicatorLabel", tp_indicator, 10, "Arial", indicator_color);
         ObjectSet("TPIndicatorLabel", OBJPROP_COLOR, indicator_color);
      }
      else
      {
         ObjectSetText("TPIndicatorLabel", "", 10, "Arial", textColor);
      }
   }
   else
   {
      ObjectSetText("TPIndicatorLabel", "", 10, "Arial", textColor);
   }
   
   // OPTIMIZATION: Update info string only if counts changed
   if(cache.buy_count != last_buy_count || cache.sell_count != last_sell_count)
   {
      cached_info_str = "Buy: " + IntegerToString(cache.buy_count) + " | Sell: " + IntegerToString(cache.sell_count) + " | Max: " + IntegerToString(MaxTotalPositions);
      ObjectSetText("InfoLabel", cached_info_str, 10, "Arial", textColor);
      last_buy_count = cache.buy_count;
      last_sell_count = cache.sell_count;
   }
   
   // OPTIMIZATION: Update profit strings only if values changed significantly
   if(MathAbs(cache.total_profit - last_total_profit) > 0.01)
   {
      color profit_color = (cache.total_profit > 0) ? clrLime : (cache.total_profit < 0) ? clrRed : textColor;
      cached_total_profit_str = "Total P&L: $" + DoubleToStr(cache.total_profit, 2);
      ObjectSetText("TotalProfitLabel", cached_total_profit_str, 10, "Arial", profit_color);
      last_total_profit = cache.total_profit;
   }
   
   if(MathAbs(cache.buy_profit - last_buy_profit) > 0.01)
   {
      color buy_color = (cache.buy_profit > 0) ? clrLime : (cache.buy_profit < 0) ? clrRed : textColor;
      cached_buy_profit_str = "Buy P&L: $" + DoubleToStr(cache.buy_profit, 2);
      ObjectSetText("BuyProfitLabel", cached_buy_profit_str, 9, "Arial", buy_color);
      last_buy_profit = cache.buy_profit;
   }
   
   if(MathAbs(cache.sell_profit - last_sell_profit) > 0.01)
   {
      color sell_color = (cache.sell_profit > 0) ? clrLime : (cache.sell_profit < 0) ? clrRed : textColor;
      cached_sell_profit_str = "Sell P&L: $" + DoubleToStr(cache.sell_profit, 2);
      ObjectSetText("SellProfitLabel", cached_sell_profit_str, 9, "Arial", sell_color);
      last_sell_profit = cache.sell_profit;
   }
   
   // Update other labels (less frequently changing)
   static datetime last_full_update = 0;
   if(TimeCurrent() - last_full_update >= 5) // Update every 5 seconds
   {
      // Average prices
      ObjectSetText("AvgBuyLabel", "Avg Buy: " + (cache.buy_avg_price > 0 ? DoubleToStr(cache.buy_avg_price, Digits) : "None"), 9, "Arial", textColor);
      ObjectSetText("AvgSellLabel", "Avg Sell: " + (cache.sell_avg_price > 0 ? DoubleToStr(cache.sell_avg_price, Digits) : "None"), 9, "Arial", textColor);
      
      // Current TP info
      string current_tp_info = "Current TP: ";
      if(cache.buy_count > 0 && TPReductionEnabled && cache.buy_count >= TPReductionPositions)
         current_tp_info += "Buy=" + DoubleToStr(ReducedTP, 0) + " ";
      else if(cache.buy_count > 0)
         current_tp_info += "Buy=" + DoubleToStr(TPPoints, 0) + " ";
         
      if(cache.sell_count > 0 && TPReductionEnabled && cache.sell_count >= TPReductionPositions)
         current_tp_info += "Sell=" + DoubleToStr(ReducedTP, 0);
      else if(cache.sell_count > 0)
         current_tp_info += "Sell=" + DoubleToStr(TPPoints, 0);
         
      if(cache.buy_count == 0 && cache.sell_count == 0)
         current_tp_info = "Current TP: " + DoubleToStr(TPPoints, 0) + " points";
         
      ObjectSetText("CurrentTPLabel", current_tp_info, 9, "Arial", 
                   (TPReductionEnabled && (cache.buy_count >= TPReductionPositions || cache.sell_count >= TPReductionPositions)) ? clrOrange : textColor);
      
      // Next DCA
      ObjectSetText("NextDCALabel", "Next DCA: " + GetNextDCADistance() + "pips", 9, "Arial", textColor);
      
      // Max Drawdown
      ObjectSetText("DrawdownLabel", "Max DD: " + DoubleToStr(MaxDrawdown, 2) + "%", 9, "Arial", textColor);
      
      // Total Trades
      ObjectSetText("TradesLabel", "Total Trades: " + IntegerToString(TotalTradesCount), 9, "Arial", textColor);
      
      // DD Status
      string dd_status = GetDDStatus();
      ObjectSetText("DDStatusLabel", dd_status, 9, "Arial", textColor);
      
      // Auto Trade Status
      ObjectSetText("AutoTradeLabel", "Auto: " + (AutoTradeEnabled ? "ON" : "OFF"), 9, "Arial", 
                   AutoTradeEnabled ? clrLime : textColor);
      
      // BB/RSI Status
      ObjectSetText("BBRSILabel", GetBBRSIStatus(), 9, "Arial", textColor);
      
      // Money Management Status
      if(MoneyManagementEnabled)
      {
         double effectiveLot = GetBaseLotSize();
         ObjectSetText("MoneyMgmtLabel", "MM ON: Base lot " + DoubleToStr(effectiveLot, 2), 9, "Arial", clrLime);
      }
      else
      {
         ObjectSetText("MoneyMgmtLabel", "MM: OFF", 9, "Arial", textColor);
      }
      
      // Next Level Display
      ObjectSetText("NextLevelsLabel", "Next: Buy L" + IntegerToString(NextBuyLevel) + " | Sell L" + IntegerToString(NextSellLevel), 9, "Arial", clrYellow);
      
      last_full_update = TimeCurrent();
   }
   
   // Update button colors based on pause status (only if changed)
   static bool last_buy_paused = false;
   static bool last_sell_paused = false;
   
   if(BuyPaused != last_buy_paused)
   {
      ObjectSet("BuyButton", OBJPROP_BGCOLOR, BuyPaused ? clrGray : clrDarkGreen);
      last_buy_paused = BuyPaused;
   }
   
   if(SellPaused != last_sell_paused)
   {
      ObjectSet("SellButton", OBJPROP_BGCOLOR, SellPaused ? clrGray : clrDarkRed);
      last_sell_paused = SellPaused;
   }
}

//+------------------------------------------------------------------+
//| Update Panel Information (Legacy - kept for compatibility)       |
//+------------------------------------------------------------------+
void UpdatePanel()
{
   UpdatePanelOptimized();
}

//+------------------------------------------------------------------+
//| Update Status                                                    |
//+------------------------------------------------------------------+
void UpdateStatus(string message)
{
   if(!PanelMinimized)
   {
      color textColor = DarkTheme ? clrWhite : clrBlack;
      ObjectSetText("StatusLabel", "Status: " + message, 10, "Arial", clrLime);
   }
   Print(message);
}

//+------------------------------------------------------------------+
//| Calculate Next DCA Distance                                      |
//+------------------------------------------------------------------+
string GetNextDCADistance()
{
   double buy_last = GetLastOrderPrice(OP_BUY);
   double sell_last = GetLastOrderPrice(OP_SELL);
   
   string result = "";
   
   if(buy_last > 0 && cache.buy_count < MaxDCALevels)
   {
      RefreshRates();
      double target_price = buy_last - DCADistance * Point;
      double current_distance = (Ask - target_price) / Point;
      if(current_distance > 0)
         result += "B:" + DoubleToStr(current_distance, 0) + " ";
      else
         result += "B:Ready ";
   }
   
   if(sell_last > 0 && cache.sell_count < MaxDCALevels)
   {
      RefreshRates();
      double target_price = sell_last + DCADistance * Point;
      double current_distance = (target_price - Bid) / Point;
      if(current_distance > 0)
         result += "S:" + DoubleToStr(current_distance, 0) + " ";
      else
         result += "S:Ready ";
   }
   
   if(result == "") 
      result = "No DCA positions";
   
   return result;
}

//+------------------------------------------------------------------+
//| Get DD Status for Display                                        |
//+------------------------------------------------------------------+
string GetDDStatus()
{
   if(!DrawdownReducerEnabled) return "DD: OFF";
   
   // OPTIMIZATION: Use cached counts
   UpdateCache();
   
   // Check for newest + oldest pairing for buys
   if(cache.buy_count >= TargetOrderLevel)
   {
      double newest_profit = 0, oldest_profit = 0;
      int highest_level = 0, lowest_level = 999999;
      bool found_newest = false, found_oldest = false;
      
      for(int i = 0; i < OrdersTotal(); i++)
      {
         if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
            OrderMagicNumber() == MagicNumber && OrderType() == OP_BUY)
         {
            int level = GetOrderLevel(OrderTicket());
            double profit = OrderProfit() + OrderSwap() + OrderCommission();
            
            if(level > highest_level)
            {
               highest_level = level;
               newest_profit = profit;
               found_newest = true;
            }
            
            if(level < lowest_level)
            {
               lowest_level = level;
               oldest_profit = profit;
               found_oldest = true;
            }
         }
      }
      
      if(found_newest && found_oldest)
      {
         double net = newest_profit + oldest_profit;
         return "DD B: L" + IntegerToString(highest_level) + "+L" + IntegerToString(lowest_level) + " = $" + DoubleToStr(net, 2);
      }
   }
   
   // Check for newest + oldest pairing for sells
   if(cache.sell_count >= TargetOrderLevel)
   {
      double newest_profit = 0, oldest_profit = 0;
      int highest_level = 0, lowest_level = 999999;
      bool found_newest = false, found_oldest = false;
      
      for(int i = 0; i < OrdersTotal(); i++)
      {
         if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
            OrderMagicNumber() == MagicNumber && OrderType() == OP_SELL)
         {
            int level = GetOrderLevel(OrderTicket());
            double profit = OrderProfit() + OrderSwap() + OrderCommission();
            
            if(level > highest_level)
            {
               highest_level = level;
               newest_profit = profit;
               found_newest = true;
            }
            
            if(level < lowest_level)
            {
               lowest_level = level;
               oldest_profit = profit;
               found_oldest = true;
            }
         }
      }
      
      if(found_newest && found_oldest)
      {
         double net = newest_profit + oldest_profit;
         return "DD S: L" + IntegerToString(highest_level) + "+L" + IntegerToString(lowest_level) + " = $" + DoubleToStr(net, 2);
      }
   }
   
   return "DD: Need " + IntegerToString(TargetOrderLevel) + " positions";
}

//+------------------------------------------------------------------+
//| Get BB/RSI Status                                                |
//+------------------------------------------------------------------+
string GetBBRSIStatus()
{
   double bb_upper = iBands(Symbol(), 0, BBPeriod, BBDeviation, 0, PRICE_CLOSE, MODE_UPPER, 1);
   double bb_lower = iBands(Symbol(), 0, BBPeriod, BBDeviation, 0, PRICE_CLOSE, MODE_LOWER, 1);
   double rsi = iRSI(Symbol(), 0, RSIPeriod, PRICE_CLOSE, 1);
   double close_price = iClose(Symbol(), 0, 1);
   
   string bb_status = "MID";
   if(close_price > bb_upper) bb_status = "ABOVE";
   else if(close_price < bb_lower) bb_status = "BELOW";
   
   return "BB:" + bb_status + " RSI:" + DoubleToStr(rsi, 1);
}

//+------------------------------------------------------------------+
//| Save Runtime Values                                              |
//+------------------------------------------------------------------+
void SaveRuntimeValues()
{
   // OPTIMIZATION: Batch save operations
   static datetime last_save = 0;
   if(TimeCurrent() - last_save < 1) return; // Don't save more than once per second
   
   GlobalVariableSet("EA_CurrentStrategy", CurrentStrategy);
   GlobalVariableSet("EA_LotSize", LotSize);
   GlobalVariableSet("EA_TPPoints", TPPoints);
   GlobalVariableSet("EA_SLPoints", SLPoints);
   GlobalVariableSet("EA_DCADistance", DCADistance);
   GlobalVariableSet("EA_Multiplier", Multiplier);
   GlobalVariableSet("EA_DrawdownReducerEnabled", DrawdownReducerEnabled ? 1 : 0);
   GlobalVariableSet("EA_DDPercentThreshold", DDPercentThreshold);
   GlobalVariableSet("EA_TargetOrderLevel", TargetOrderLevel);
   GlobalVariableSet("EA_BuyPaused", BuyPaused ? 1 : 0);
   GlobalVariableSet("EA_SellPaused", SellPaused ? 1 : 0);
   GlobalVariableSet("EA_MoneyMgmtEnabled", MoneyManagementEnabled ? 1 : 0);
   GlobalVariableSet("EA_TPReductionEnabled", TPReductionEnabled ? 1 : 0);
   GlobalVariableSet("EA_TPReductionPositions", TPReductionPositions);
   GlobalVariableSet("EA_ReducedTP", ReducedTP);
   // Save S2 consecutive loss counters
   GlobalVariableSet("EA_S2_BuyConsecutiveLosses", S2_BuyConsecutiveLosses);
   GlobalVariableSet("EA_S2_SellConsecutiveLosses", S2_SellConsecutiveLosses);
   GlobalVariableSet("EA_S2_LastBuyTicket", S2_LastBuyTicket);
   GlobalVariableSet("EA_S2_LastSellTicket", S2_LastSellTicket);
   // Save level counters
   SaveLevelCounters();
   
   last_save = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Load Runtime Values                                              |
//+------------------------------------------------------------------+
void LoadRuntimeValues()
{
   if(GlobalVariableCheck("EA_CurrentStrategy"))
      CurrentStrategy = (STRATEGY_TYPE)GlobalVariableGet("EA_CurrentStrategy");
   if(GlobalVariableCheck("EA_LotSize"))
      LotSize = GlobalVariableGet("EA_LotSize");
   if(GlobalVariableCheck("EA_TPPoints"))
      TPPoints = GlobalVariableGet("EA_TPPoints");
   if(GlobalVariableCheck("EA_SLPoints"))
      SLPoints = GlobalVariableGet("EA_SLPoints");
   if(GlobalVariableCheck("EA_DCADistance"))
      DCADistance = GlobalVariableGet("EA_DCADistance");
   if(GlobalVariableCheck("EA_Multiplier"))
      Multiplier = GlobalVariableGet("EA_Multiplier");
   if(GlobalVariableCheck("EA_DrawdownReducerEnabled"))
      DrawdownReducerEnabled = GlobalVariableGet("EA_DrawdownReducerEnabled") > 0;
   if(GlobalVariableCheck("EA_DDPercentThreshold"))
      DDPercentThreshold = GlobalVariableGet("EA_DDPercentThreshold");
   if(GlobalVariableCheck("EA_TargetOrderLevel"))
      TargetOrderLevel = (int)GlobalVariableGet("EA_TargetOrderLevel");
   if(GlobalVariableCheck("EA_BuyPaused"))
      BuyPaused = GlobalVariableGet("EA_BuyPaused") > 0;
   if(GlobalVariableCheck("EA_SellPaused"))
      SellPaused = GlobalVariableGet("EA_SellPaused") > 0;
   if(GlobalVariableCheck("EA_MoneyMgmtEnabled"))
      MoneyManagementEnabled = GlobalVariableGet("EA_MoneyMgmtEnabled") > 0;
   if(GlobalVariableCheck("EA_TPReductionEnabled"))
      TPReductionEnabled = GlobalVariableGet("EA_TPReductionEnabled") > 0;
   if(GlobalVariableCheck("EA_TPReductionPositions"))
      TPReductionPositions = (int)GlobalVariableGet("EA_TPReductionPositions");
   if(GlobalVariableCheck("EA_ReducedTP"))
      ReducedTP = GlobalVariableGet("EA_ReducedTP");
   // Load S2 consecutive loss counters
   if(GlobalVariableCheck("EA_S2_BuyConsecutiveLosses"))
      S2_BuyConsecutiveLosses = (int)GlobalVariableGet("EA_S2_BuyConsecutiveLosses");
   if(GlobalVariableCheck("EA_S2_SellConsecutiveLosses"))
      S2_SellConsecutiveLosses = (int)GlobalVariableGet("EA_S2_SellConsecutiveLosses");
   if(GlobalVariableCheck("EA_S2_LastBuyTicket"))
      S2_LastBuyTicket = (int)GlobalVariableGet("EA_S2_LastBuyTicket");
   if(GlobalVariableCheck("EA_S2_LastSellTicket"))
      S2_LastSellTicket = (int)GlobalVariableGet("EA_S2_LastSellTicket");
   // Load level counters
   LoadLevelCounters();
}

//+------------------------------------------------------------------+
//| Save Level Counters                                              |
//+------------------------------------------------------------------+
void SaveLevelCounters()
{
   GlobalVariableSet("EA_NextBuyLevel", NextBuyLevel);
   GlobalVariableSet("EA_NextSellLevel", NextSellLevel);
}

//+------------------------------------------------------------------+
//| Load Level Counters                                              |
//+------------------------------------------------------------------+
void LoadLevelCounters()
{
   if(GlobalVariableCheck("EA_NextBuyLevel"))
      NextBuyLevel = (int)GlobalVariableGet("EA_NextBuyLevel");
   if(GlobalVariableCheck("EA_NextSellLevel"))
      NextSellLevel = (int)GlobalVariableGet("EA_NextSellLevel");
      
   // Synchronize with existing orders if needed
   SynchronizeLevelCounters();
}

//+------------------------------------------------------------------+
//| Save Panel Settings                                              |
//+------------------------------------------------------------------+
void SavePanelSettings()
{
   GlobalVariableSet("EA_PanelX", PanelX);
   GlobalVariableSet("EA_PanelY", PanelY);
   GlobalVariableSet("EA_PanelMinimized", PanelMinimized ? 1 : 0);
   GlobalVariableSet("EA_DarkTheme", DarkTheme ? 1 : 0);
   GlobalVariableSet("EA_AutoTradeEnabled", AutoTradeEnabled ? 1 : 0);
}

//+------------------------------------------------------------------+
//| Load Panel Settings                                              |
//+------------------------------------------------------------------+
void LoadPanelSettings()
{
   if(GlobalVariableCheck("EA_PanelX"))
      PanelX = (int)GlobalVariableGet("EA_PanelX");
   if(GlobalVariableCheck("EA_PanelY"))
      PanelY = (int)GlobalVariableGet("EA_PanelY");
   if(GlobalVariableCheck("EA_PanelMinimized"))
      PanelMinimized = GlobalVariableGet("EA_PanelMinimized") > 0;
   if(GlobalVariableCheck("EA_DarkTheme"))
      DarkTheme = GlobalVariableGet("EA_DarkTheme") > 0;
   if(GlobalVariableCheck("EA_AutoTradeEnabled"))
      AutoTradeEnabled = GlobalVariableGet("EA_AutoTradeEnabled") > 0;
}

//+------------------------------------------------------------------+
//| Delete All Objects                                               |
//+------------------------------------------------------------------+
void DeleteAllObjects()
{
   // OPTIMIZATION: Only delete objects we created
   for(int i = 0; i < ArraySize(PanelObjects); i++)
   {
      if(PanelObjects[i] != "")
         ObjectDelete(PanelObjects[i]);
   }
}

//+------------------------------------------------------------------+
//| Synchronize Level Counters with Existing Orders                 |
//+------------------------------------------------------------------+
void SynchronizeLevelCounters()
{
   int highest_buy_level = 0;
   int highest_sell_level = 0;
   
   // Scan all existing orders to find highest levels
   for(int i = 0; i < OrdersTotal(); i++)
   {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES) && OrderSymbol() == Symbol() && 
         OrderMagicNumber() == MagicNumber)
      {
         int level = GetOrderLevel(OrderTicket());
         
         if(OrderType() == OP_BUY && level > highest_buy_level)
            highest_buy_level = level;
         else if(OrderType() == OP_SELL && level > highest_sell_level)
            highest_sell_level = level;
      }
   }
   
   // Update next levels if we found higher ones
   if(highest_buy_level >= NextBuyLevel)
   {
      NextBuyLevel = highest_buy_level + 1;
      Print("Synchronized NextBuyLevel to: L", NextBuyLevel, " (found existing L", highest_buy_level, ")");
   }
   
   if(highest_sell_level >= NextSellLevel)
   {
      NextSellLevel = highest_sell_level + 1;
      Print("Synchronized NextSellLevel to: L", NextSellLevel, " (found existing L", highest_sell_level, ")");
   }
   
   // Save the synchronized values
   SaveLevelCounters();
}
//+------------------------------------------------------------------+
