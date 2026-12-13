import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/cubit/expense/tracker_expense_cubit.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/cubit/expense/tracker_expense_state.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/add_transaction_screen.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/tracker_financial_summary_card.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/tracker_transaction_card.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class TrackerIncomeExpensesWidget extends StatefulWidget {
  const TrackerIncomeExpensesWidget({super.key});

  @override
  State<TrackerIncomeExpensesWidget> createState() =>
      _TrackerIncomeExpensesWidgetState();
}

class _TrackerIncomeExpensesWidgetState
    extends State<TrackerIncomeExpensesWidget> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _openScreen(BuildContext context, {IncomeExpenseModel? record}) {
    final cubit = context.read<TrackerExpenseCubit>();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: AddTransactionScreen(record: record),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    IncomeExpenseModel record,
  ) async {
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.deleteTransaction),
          content: Text(l10n.confirmDeleteTransaction),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                l10n.delete,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true && context.mounted) {
      await context.read<TrackerExpenseCubit>().deleteRecord(record.id);
    }
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.deleteAllRecords),
          content: Text(l10n.confirmDeleteAllRecords),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                l10n.delete,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true && context.mounted) {
      try {
        await context.read<TrackerExpenseCubit>().deleteAllRecords();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.deleteAllRecordsError)));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isArabic = Directionality.of(context) == TextDirection.rtl;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    final scrollbarColor = primaryColor;
    final currency = context.currencySymbol;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openScreen(context),
        backgroundColor: primaryColor,
        elevation: 2,
        icon: Icon(Icons.add_rounded, color: ColorManager.white, size: 21.r),
        label: Text(
          l10n.addTransaction,
          style: GoogleFonts.inter(
            fontSize: 14.sp,
            fontWeight: FontWeight.bold,
            color: ColorManager.white,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: REdgeInsets.all(16),
          child: BlocBuilder<TrackerExpenseCubit, TrackerExpenseState>(
            builder: (context, state) {
              if (state is TrackerExpenseLoading ||
                  state is TrackerExpenseInitial) {
                return const Center(child: CircularProgressIndicator());
              }

              if (state is TrackerExpenseError) {
                return Center(child: Text(state.message));
              }

              final records = state is TrackerExpenseLoaded
                  ? state.records
                  : state is TrackerExpenseActionLoading
                  ? state.records
                  : <IncomeExpenseModel>[];

              double totalIncome = 0;
              double totalExpenses = 0;

              for (final record in records) {
                totalIncome += record.incomeAmount;
                totalExpenses += record.expenseAmount;
              }

              return Stack(
                children: [
                  ScrollbarTheme(
                    data: ScrollbarThemeData(
                      thumbColor: WidgetStatePropertyAll(scrollbarColor),
                      thickness: WidgetStatePropertyAll(5.w),
                      radius: Radius.circular(8.r),
                      minThumbLength: 36.h,
                    ),
                    child: Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      trackVisibility: true,
                      interactive: true,
                      scrollbarOrientation: ScrollbarOrientation.right,
                      child: CustomScrollView(
                        controller: _scrollController,
                        slivers: [
                          SliverToBoxAdapter(
                            child: TrackerFinancialSummaryCard(
                              totalIncome: totalIncome,
                              totalExpenses: totalExpenses,
                              netBalance: totalIncome - totalExpenses,
                            ),
                          ),
                          SliverToBoxAdapter(child: SizedBox(height: 20.h)),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: REdgeInsets.symmetric(horizontal: 4),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    l10n.transactionHistory,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        l10n.trackerRecords(
                                          records.length.toString(),
                                        ),
                                        style: theme.textTheme.bodySmall,
                                      ),
                                      if (records.isNotEmpty) ...[
                                        SizedBox(width: 8.w),
                                        IconButton(
                                          onPressed:
                                              state
                                                  is TrackerExpenseActionLoading
                                              ? null
                                              : () =>
                                                    _confirmDeleteAll(context),
                                          tooltip: l10n.deleteAllRecords,
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.delete_sweep_outlined,
                                            color: Colors.red,
                                            size: 22.r,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(child: SizedBox(height: 10.h)),
                          if (records.isEmpty)
                            SliverToBoxAdapter(
                              child: Container(
                                padding: REdgeInsets.all(32),
                                alignment: Alignment.center,
                                child: Text(
                                  l10n.noTransactions,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            )
                          else
                            SliverPadding(
                              padding: REdgeInsets.only(left: 0, right: 11),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate((
                                  context,
                                  index,
                                ) {
                                  final record = records[index];

                                  return TrackerTransactionCard(
                                    record: record,
                                    onDelete: () {
                                      _confirmDelete(context, record);
                                    },
                                    onEdit: () {
                                      _openScreen(context, record: record);
                                    },
                                  );
                                }, childCount: records.length),
                              ),
                            ),
                          SliverToBoxAdapter(child: SizedBox(height: 10.h)),
                        ],
                      ),
                    ),
                  ),
                  if (state is TrackerExpenseActionLoading)
                    const Center(child: CircularProgressIndicator()),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
