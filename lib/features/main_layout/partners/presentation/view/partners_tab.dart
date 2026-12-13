import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/costants/color_manager.dart';
import 'package:smart_installment_management/core/utils/extensions/extensions.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/core/widgets/custom_search_text_field.dart';
import 'package:smart_installment_management/features/main_layout/groups/presentation/widgets/filter_chips_list.dart';
import 'package:smart_installment_management/features/main_layout/home/data/cubit/home_cubit.dart';
import 'package:smart_installment_management/features/main_layout/home/data/cubit/home_state.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/cubit/partner_cubit.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/cubit/partner_state.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/model/partner_model.dart';
import 'package:smart_installment_management/features/main_layout/partners/data/services/partner_report.dart';
import 'package:smart_installment_management/features/main_layout/partners/presentation/widgets/add_partner_bottom_sheet.dart';
import 'package:smart_installment_management/features/main_layout/partners/presentation/widgets/partner_card.dart';
import 'package:smart_installment_management/features/main_layout/partners/presentation/widgets/partners_empty_state.dart';
import 'package:smart_installment_management/features/main_layout/partners/presentation/widgets/project_archive_page.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class PartnersTab extends StatefulWidget {
  const PartnersTab({super.key});

  @override
  State<PartnersTab> createState() => _PartnersTabState();
}

class _PartnersTabState extends State<PartnersTab> {
  late final TextEditingController _searchController;
  late final ScrollController _partnersScrollController;

  int _selectedFilterIndex = 0;
  String _searchQuery = '';
  String? _activeArchiveId;
  bool _isProjectActionLoading = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _partnersScrollController = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final homeState = context.read<HomeCubit>().state;
      if (homeState is HomeSuccess) {
        context.read<PartnerCubit>().updateHomeNewCapital(homeState.newCapital);
      }
    });

    _loadLatestUndoArchive();
  }

  Future<void> _loadLatestUndoArchive() async {
    try {
      final archives = await context.read<PartnerCubit>().getProjectArchives();

      if (!mounted) return;

      final availableArchives = archives.where((archive) {
        return archive['isUndone'] != true;
      }).toList();

      availableArchives.sort((first, second) {
        final firstDate = DateTime.tryParse(
          first['archivedAt']?.toString() ?? '',
        );

        final secondDate = DateTime.tryParse(
          second['archivedAt']?.toString() ?? '',
        );

        if (firstDate == null && secondDate == null) return 0;
        if (firstDate == null) return 1;
        if (secondDate == null) return -1;

        return secondDate.compareTo(firstDate);
      });

      setState(() {
        _activeArchiveId = availableArchives.isEmpty
            ? null
            : (availableArchives.first['archiveId'] ??
                      availableArchives.first['id'])
                  ?.toString();
      });
    } catch (error) {
      debugPrint('Load project archive error: $error');
    }
  }

  Future<void> _createNewProject() async {
    final isArabic = Directionality.of(context) == TextDirection.rtl;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isArabic ? 'بدء مشروع جديد' : 'New Project'),
        content: Text(
          isArabic
              ? 'سيتم أرشفة بيانات المشروع الحالي، وتصفير أرباحه، ونقل رأس المال الجديد لكل شريك إلى رأس ماله الأساسي. العملاء والجروبات والتحصيلات ستظل كما هي. هل تريد المتابعة؟'
              : 'The current project will be archived. Profits will reset and each partner new capital will become their main capital. Customers, groups and collections will remain unchanged. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isArabic ? 'إلغاء' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isArabic ? 'بدء المشروع' : 'Start Project'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final homeState = context.read<HomeCubit>().state;

    if (homeState is! HomeSuccess) {
      UiUtils.showError(
        context,
        isArabic ? 'بيانات الكاش غير جاهزة' : 'Cash data is not ready',
      );
      return;
    }

    final openingCash = homeState.cashPartner;

    if (!openingCash.isFinite || openingCash < 0) {
      UiUtils.showError(
        context,
        isArabic ? 'قيمة الكاش غير صحيحة' : 'Invalid cash value',
      );
      return;
    }

    setState(() => _isProjectActionLoading = true);

    UiUtils.showLoading(context);

    try {
      final archiveId = await context.read<PartnerCubit>().createNewProject(
        openingCash: openingCash,
      );

      if (!mounted) return;

      setState(() {
        _activeArchiveId = archiveId;
      });

      UiUtils.showToast(
        isArabic
            ? 'تم إنشاء المشروع وأرشفة المشروع السابق'
            : 'New project created successfully',
      );
    } catch (error, stackTrace) {
      debugPrint('Create new project error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        UiUtils.showError(
          context,
          isArabic ? 'تعذر إنشاء المشروع' : 'Could not create the project',
        );
      }
    } finally {
      UiUtils.hideLoading(context);

      if (mounted) {
        setState(() => _isProjectActionLoading = false);
      }
    }
  }

  Future<void> _undoNewProject() async {
    final archiveId = _activeArchiveId;

    if (archiveId == null) return;

    final isArabic = Directionality.of(context) == TextDirection.rtl;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isArabic ? 'التراجع عن المشروع الجديد' : 'Undo New Project',
        ),
        content: Text(
          isArabic
              ? 'سيتم استرجاع بيانات المشروع السابق بما فيها الشركاء ورؤوس الأموال والأرباح وسجلات Tracker. هل تريد المتابعة؟'
              : 'The previous project data will be restored, including partners, capitals, profits and Tracker records. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isArabic ? 'إلغاء' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isArabic ? 'تراجع' : 'Undo'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isProjectActionLoading = true);

    UiUtils.showLoading(context);

    try {
      await context.read<PartnerCubit>().undoNewProject(archiveId: archiveId);

      if (!mounted) return;

      setState(() {
        _activeArchiveId = null;
      });

      UiUtils.showToast(
        isArabic ? 'تم استرجاع المشروع السابق' : 'Previous project restored',
      );

      await _loadLatestUndoArchive();
    } catch (error, stackTrace) {
      debugPrint('Undo project error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        UiUtils.showError(
          context,
          isArabic
              ? 'تعذر التراجع. قد تكون هناك تعديلات مالية أحدث.'
              : 'Undo failed. Newer financial changes may exist.',
        );
      }
    } finally {
      UiUtils.hideLoading(context);

      if (mounted) {
        setState(() => _isProjectActionLoading = false);
      }
    }
  }

  void _openProjectArchive() {
    final partnerCubit = context.read<PartnerCubit>();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: partnerCubit,
          child: const ProjectArchivePage(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _partnersScrollController.dispose();
    super.dispose();
  }

  List<PartnerModel> _filterPartners(List<PartnerModel> partners) {
    final query = _searchQuery.trim().toLowerCase();

    final filteredPartners = partners.where((partner) {
      final matchesFilter = switch (_selectedFilterIndex) {
        1 => partner.isAdmin,
        2 => partner.isSecondary,
        _ => true,
      };

      final matchesSearch =
          query.isEmpty ||
          partner.name.toLowerCase().contains(query) ||
          partner.phone.toLowerCase().contains(query) ||
          partner.address.toLowerCase().contains(query);

      return matchesFilter && matchesSearch;
    }).toList();

    filteredPartners.sort((first, second) {
      final typeCompare = _getPartnerOrder(
        first,
      ).compareTo(_getPartnerOrder(second));

      if (typeCompare != 0) return typeCompare;

      final profitMarginCompare = second.profitMargin.compareTo(
        first.profitMargin,
      );

      if (profitMarginCompare != 0) return profitMarginCompare;

      final capitalCompare = second.mainCapital.compareTo(first.mainCapital);

      if (capitalCompare != 0) return capitalCompare;

      return first.name.compareTo(second.name);
    });

    return filteredPartners;
  }

  int _getPartnerOrder(PartnerModel partner) {
    if (partner.isAdmin) return 0;
    return 1;
  }

  void _showAddPartnerSheet(BuildContext context) {
    final cubit = context.read<PartnerCubit>();

    AddPartnerBottomSheet.show(
      context,
      adminProfitMargin: 100,
      secondaryProfitTotal: cubit.secondaryProfitTotal,
      existingPartners: cubit.state.partners,
      homeNewCapital: cubit.state.homeNewCapital,
      onPartnerAdded: cubit.addPartner,
    );
  }

  void _showEditPartnerSheet(BuildContext context, PartnerModel partner) {
    final cubit = context.read<PartnerCubit>();

    AddPartnerBottomSheet.show(
      context,
      partnerToEdit: partner,
      adminProfitMargin: 100,
      secondaryProfitTotal: cubit.secondaryProfitTotal,
      existingPartners: cubit.state.partners,
      homeNewCapital: cubit.state.homeNewCapital,
      onPartnerAdded: cubit.updatePartner,
    );
  }

  Future<void> _confirmDeletePartner(
    BuildContext context,
    PartnerModel partner,
  ) async {
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dialogL10n = AppLocalizations.of(dialogContext)!;

        return AlertDialog(
          title: Text(dialogL10n.deletePartner),
          content: Text(dialogL10n.confirmDeletePartner(partner.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(dialogL10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                dialogL10n.delete,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    final cubit = context.read<PartnerCubit>();

    UiUtils.showLoading(context);

    var success = false;

    try {
      success = await cubit.deletePartner(partner.id);
    } catch (error, stackTrace) {
      debugPrint('Delete partner error: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      UiUtils.hideLoading(context);
    }

    if (!context.mounted) return;

    if (success) {
      UiUtils.showToast(l10n.partnerDeletedSuccessfully);
    } else {
      UiUtils.showError(context, l10n.operationFailed);
    }
  }

  Future<void> _generatePartnerReport({
    required List<PartnerModel> partners,
    required String currency,
    required bool isArabic,
  }) async {
    if (partners.isEmpty) return;

    UiUtils.showLoading(context);

    try {
      debugPrint('Partner PDF: Starting...');
      debugPrint('Partner PDF: Partners count = ${partners.length}');

      await PartnerReport.generateAndPrint(
        partners: partners,
        currency: currency,
        isArabic: isArabic,
      );

      debugPrint('Partner PDF: Completed');
    } catch (error, stackTrace) {
      debugPrint('Partner PDF ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        UiUtils.showError(context, error.toString());
      }
    } finally {
      if (mounted) {
        UiUtils.hideLoading(context);
      }
    }
  }

  Widget _buildPartnerSummaryItem({
    required BuildContext context,
    required String title,
    required String value,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: REdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: isDark
                ? ColorManager.greenAccent
                : ColorManager.primaryColor,
            size: 22.r,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.sp,
                    color: theme.hintColor,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: theme.textTheme.bodyLarge?.color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isArabic = Directionality.of(context) == TextDirection.rtl;
    final isDark = theme.brightness == Brightness.dark;

    final archiveColor = isDark
        ? ColorManager.darkAccentGreen1
        : ColorManager.primaryColor;

    final newProjectColor = isDark
        ? ColorManager.darkAccentGreen
        : ColorManager.green;

    final undoColor = isDark
        ? ColorManager.warningYellow
        : ColorManager.warningOrange;

    final scrollbarColor = theme.brightness == Brightness.dark
        ? ColorManager.darkAccentGreen
        : ColorManager.primaryColor;

    final filters = [l10n.all, l10n.admin, l10n.secondaryPartner];

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddPartnerSheet(context),
        child: Icon(Icons.add, color: ColorManager.white, size: 28.r),
      ),
      body: BlocListener<HomeCubit, HomeState>(
        listener: (context, homeState) {
          if (_isProjectActionLoading) return;

          if (homeState is HomeSuccess) {
            context.read<PartnerCubit>().updateHomeNewCapital(
              homeState.newCapital,
            );
          }
        },
        child: BlocBuilder<HomeCubit, HomeState>(
          builder: (context, homeState) {
            final homeNewCapital = homeState is HomeSuccess
                ? homeState.newCapital
                : 0.0;

            return BlocBuilder<PartnerCubit, PartnerState>(
              builder: (context, state) {
                if (state.isLoading && state.partners.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                double totalCapital = 0;

                for (final partner in state.partners) {
                  totalCapital += partner.mainCapital;
                }

                // final filteredPartners = _filterPartners(state.partners);
                // double filteredTotalCapital = 0;
                //
                // for (final partner in filteredPartners) {
                //   filteredTotalCapital += partner.mainCapital;
                // }

                final hasPartners = state.partners.isNotEmpty;
                final filteredPartners = _filterPartners(state.partners);
                double filteredTotalCapital = 0;

                for (final partner in filteredPartners) {
                  filteredTotalCapital += partner.mainCapital;
                }

                return SafeArea(
                  child: Padding(
                    padding: REdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: 16.h),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.partners,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontSize: 20.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Wrap(
                              spacing: 8.w,
                              runSpacing: 8.h,
                              children: [
                                IconButton(
                                  tooltip: isArabic
                                      ? 'تقرير الشركاء PDF'
                                      : 'Partners PDF Report',
                                  onPressed: state.partners.isEmpty
                                      ? null
                                      : () {
                                    _generatePartnerReport(
                                      partners: state.partners,
                                      currency: context.currencySymbolWithoutListening,
                                      isArabic: isArabic,
                                    );
                                  },
                                  style: IconButton.styleFrom(
                                    foregroundColor: isDark
                                        ? ColorManager.unPaidDarkColor
                                        : ColorManager.unPaidLightColor,
                                    backgroundColor: (isDark
                                        ? ColorManager.unPaidDarkColor
                                        : ColorManager.unPaidLightColor)
                                        .withValues(alpha: 0.12),
                                  ),
                                  icon: const Icon(Icons.picture_as_pdf_outlined),
                                ),
                                IconButton(
                                  tooltip: isArabic
                                      ? 'أرشيف المشاريع'
                                      : 'Projects Archive',
                                  onPressed: _openProjectArchive,
                                  style: IconButton.styleFrom(
                                    foregroundColor: archiveColor,
                                    backgroundColor: archiveColor.withValues(
                                      alpha: 0.12,
                                    ),
                                  ),
                                  icon: const Icon(Icons.archive_outlined),
                                ),
                                IconButton(
                                  tooltip: isArabic
                                      ? 'مشروع جديد'
                                      : 'New Project',
                                  onPressed: _isProjectActionLoading
                                      ? null
                                      : _createNewProject,
                                  style: IconButton.styleFrom(
                                    foregroundColor: newProjectColor,
                                    backgroundColor: newProjectColor.withValues(
                                      alpha: 0.12,
                                    ),
                                  ),
                                  icon: const Icon(Icons.add_box_outlined),
                                ),
                                if (_activeArchiveId != null)
                                  IconButton(
                                    tooltip: isArabic
                                        ? 'تراجع عن المشروع الجديد'
                                        : 'Undo',
                                    onPressed: _isProjectActionLoading
                                        ? null
                                        : _undoNewProject,
                                    style: IconButton.styleFrom(
                                      foregroundColor: undoColor,
                                      backgroundColor: undoColor.withValues(
                                        alpha: 0.12,
                                      ),
                                    ),
                                    icon: const Icon(Icons.undo),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        if (hasPartners) ...[
                          SizedBox(height: 10.h),
                          CustomSearchTextField(
                            controller: _searchController,
                            hintText: '${l10n.search_partners}...',
                            onChanged: (value) {
                              setState(() {
                                _searchQuery = value;
                              });
                            },
                          ),
                          SizedBox(height: 12.h),
                          FilterChipsList(
                            filters: filters,
                            selectedIndex: _selectedFilterIndex,
                            onSelected: (index) {
                              setState(() {
                                _selectedFilterIndex = index;
                              });
                            },
                          ),
                          SizedBox(height: 12.h),
                          Row(
                            children: [
                              Expanded(
                                child: _buildPartnerSummaryItem(
                                  context: context,
                                  title: l10n.totalMainCapital,
                                  value:
                                      '${filteredTotalCapital.toStringAsFixed(1)} ${context.currencySymbol}',
                                  icon: Icons.account_balance_wallet_outlined,
                                ),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: _buildPartnerSummaryItem(
                                  context: context,
                                  title: l10n.partnersCount,
                                  value: filteredPartners.length.toString(),
                                  icon: Icons.people_outline,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 16.h),
                        ] else ...[
                          SizedBox(height: 16.h),
                        ],
                        Expanded(
                          child: !hasPartners
                              ? const PartnersEmptyState()
                              : filteredPartners.isEmpty
                              ? Center(
                                  child: Text(
                                    l10n.noPartnersFound,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                )
                              : ScrollbarTheme(
                                  data: ScrollbarThemeData(
                                    thumbColor: WidgetStatePropertyAll(
                                      scrollbarColor,
                                    ),
                                    thickness: WidgetStatePropertyAll(5.w),
                                    radius: Radius.circular(8.r),
                                    minThumbLength: 36.h,
                                  ),
                                  child: Scrollbar(
                                    controller: _partnersScrollController,
                                    thumbVisibility: true,
                                    trackVisibility: true,
                                    interactive: true,
                                    scrollbarOrientation:
                                        ScrollbarOrientation.right,
                                    child: ListView.separated(
                                      controller: _partnersScrollController,
                                      padding: REdgeInsets.only(
                                        bottom: 24,
                                        left: 0,
                                        right: 11,
                                      ),
                                      itemCount: filteredPartners.length,
                                      separatorBuilder: (_, _) =>
                                          SizedBox(height: 12.h),
                                      itemBuilder: (context, index) {
                                        final partner = filteredPartners[index];

                                        return PartnerCard(
                                          partner: partner,
                                          currency: context.currencySymbol,
                                          totalCapital: totalCapital,
                                          homeNewCapital: homeNewCapital,
                                          secondaryProfitTotal: context
                                              .read<PartnerCubit>()
                                              .secondaryProfitTotal,
                                          onEdit: () {
                                            _showEditPartnerSheet(
                                              context,
                                              partner,
                                            );
                                          },
                                          onDelete: () {
                                            _confirmDeletePartner(
                                              context,
                                              partner,
                                            );
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
