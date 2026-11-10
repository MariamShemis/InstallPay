import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/cubit/expense/tracker_expense_cubit.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/cubit/expense/tracker_expense_state.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/tracker_financial_summary_card.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/tracker_transaction_card.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

import 'add_transaction_bottom_sheet.dart';

class TrackerIncomeExpensesWidget extends StatelessWidget {
  const TrackerIncomeExpensesWidget({super.key});

  void _openSheet(BuildContext context, {IncomeExpenseModel? record}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: context.read<TrackerExpenseCubit>(),
        child: AddTransactionBottomSheet(record: record),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    return Builder(
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: REdgeInsets.all(16.0),
            child: Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _openSheet(context),
                backgroundColor: primaryColor,
                elevation: 2,
                icon: Icon(
                  Icons.add_rounded,
                  color: ColorManager.white,
                  size: 21.r,
                ),
                label: Text(
                  l10n.addTransaction,
                  style: GoogleFonts.inter(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: ColorManager.white,
                  ),
                ),
              ),
              body: BlocBuilder<TrackerExpenseCubit, TrackerExpenseState>(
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
                      CustomScrollView(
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    l10n.trackerRecords(
                                      records.length.toString(),
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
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
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            )
                          else
                            SliverList(
                              delegate: SliverChildBuilderDelegate((
                                context,
                                index,
                              ) {
                                final record = records[index];

                                return TrackerTransactionCard(
                                  record: record,
                                  onDelete: () =>
                                      _confirmDelete(context, record),
                                  onEdit: () =>
                                      _openSheet(context, record: record),
                                );
                              }, childCount: records.length),
                            ),
                          SliverToBoxAdapter(child: SizedBox(height: 10.h)),
                        ],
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
      },
    );
  }
}
