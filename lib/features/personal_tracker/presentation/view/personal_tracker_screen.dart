import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/features/main_layout/tracker/data/model/income_expense_model.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/tracker_financial_summary_card.dart';
import 'package:smart_installment_management/features/main_layout/tracker/presentation/widgets/expenses_widget/tracker_transaction_card.dart';
import 'package:smart_installment_management/features/personal_tracker/data/cubit/personal_tracker_cubit.dart';
import 'package:smart_installment_management/features/personal_tracker/data/cubit/personal_tracker_state.dart';
import 'package:smart_installment_management/features/personal_tracker/presentation/widgets/add_personal_transaction_screen.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class PersonalTrackerScreen extends StatelessWidget {
  const PersonalTrackerScreen({super.key});

  void _openAddScreen(BuildContext context, {IncomeExpenseModel? record}) {
    final cubit = context.read<PersonalTrackerCubit>();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: AddPersonalWalletScreen(record: record),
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
          title: Text(l10n.deleteWalletEntry),
          content: Text(l10n.confirmDeleteWalletEntry),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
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
      await context.read<PersonalTrackerCubit>().deleteRecord(record.id);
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
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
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
        await context.read<PersonalTrackerCubit>().deleteAllRecords();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final primaryColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? ColorManager.white : ColorManager.black,
          ),
        ),
        title: Text(
          l10n.personalWallet,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddScreen(context),
        backgroundColor: primaryColor,
        icon: Icon(Icons.add_rounded, color: ColorManager.white),
        label: Text(
          l10n.addWalletEntry,
          style: GoogleFonts.inter(
            fontSize: 14.sp,
            fontWeight: FontWeight.bold,
            color: ColorManager.white,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: REdgeInsets.all(16),
          child: BlocBuilder<PersonalTrackerCubit, PersonalTrackerState>(
            builder: (context, state) {
              if (state is PersonalTrackerInitial ||
                  state is PersonalTrackerLoading) {
                return const Center(child: CircularProgressIndicator());
              }

              if (state is PersonalTrackerError &&
                  state is! PersonalTrackerActionLoading) {
                return Center(child: Text(state.message));
              }

              final List<IncomeExpenseModel> records;

              if (state is PersonalTrackerLoaded) {
                records = state.records;
              } else if (state is PersonalTrackerActionLoading) {
                records = state.records;
              } else {
                records = [];
              }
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
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                l10n.walletHistory,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    l10n.walletRecords(
                                      records.length.toString(),
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                  if (records.isNotEmpty) ...[
                                    SizedBox(width: 8.w),
                                    IconButton(
                                      onPressed:
                                          state is PersonalTrackerActionLoading
                                          ? null
                                          : () => _confirmDeleteAll(context),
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
                              l10n.noWalletRecords,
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
                              showPhoneNumber: false,
                              onDelete: () {
                                _confirmDelete(context, record);
                              },
                              onEdit: () {
                                _openAddScreen(context, record: record);
                              },
                            );
                          }, childCount: records.length),
                        ),
                      SliverToBoxAdapter(child: SizedBox(height: 75.h)),
                    ],
                  ),
                  if (state is PersonalTrackerActionLoading)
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
