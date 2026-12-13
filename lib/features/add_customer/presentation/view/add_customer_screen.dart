import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:smart_installment_management/core/firebase/taqseet_firestore_services.dart';
import 'package:smart_installment_management/core/utils/helper/saturday_calendar_localizations.dart';
import 'package:smart_installment_management/core/utils/ui_utils.dart';
import 'package:smart_installment_management/features/add_customer/data/cubit/add_customer_cubit.dart';
import 'package:smart_installment_management/features/add_customer/data/cubit/add_customer_state.dart';
import 'package:smart_installment_management/features/add_customer/presentation/widgets/confirm_contract_dialog.dart';
import 'package:smart_installment_management/features/add_customer/presentation/widgets/contract_information_card.dart';
import 'package:smart_installment_management/features/add_customer/presentation/widgets/personal_information_card.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/l10n/app_localizations.dart';

class AddCustomerScreen extends StatefulWidget {
  final CustomerModel? customer;

  const AddCustomerScreen({super.key, this.customer});

  @override
  State<AddCustomerScreen> createState() => _AddCustomerScreenState();
}

class _AddCustomerScreenState extends State<AddCustomerScreen> {
  static const String _otherGroupId = '__other__';
  static const String _otherGroupName = 'Other';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  String _selectedGroupId = _otherGroupId;
  String _selectedGroupName = _otherGroupName;

  File? _selectedImage;

  final AddCustomerCubit _addCustomerCubit = AddCustomerCubit();

  final _nameController = TextEditingController();
  final _phoneNumber1Controller = TextEditingController();
  final _phoneNumber2Controller = TextEditingController();
  final _addressController = TextEditingController();

  final _contractDateController = TextEditingController();
  final _contractNameController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _installmentAmountController = TextEditingController();
  final _firstInstallmentDateController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _advancePaymentController = TextEditingController();
  final _totalCostController = TextEditingController();
  final _debtAmountController = TextEditingController();

  String _installmentType = 'Monthly';

  @override
  void initState() {
    super.initState();

    final customer = widget.customer;

    if (customer != null) {
      _selectedGroupId =
          customer.groupId.isEmpty &&
              customer.groupName.trim().toLowerCase() == 'other'
          ? _otherGroupId
          : customer.groupId;

      _selectedGroupName = customer.groupName.trim().isEmpty
          ? _otherGroupName
          : customer.groupName;

      _nameController.text = customer.customerName;
      _phoneNumber1Controller.text = customer.phoneNumber1.isNotEmpty
          ? customer.phoneNumber1
          : customer.customerPhone;

      _phoneNumber2Controller.text = customer.phoneNumber2;
      _addressController.text = customer.address;

      _contractDateController.text = customer.contractDate;
      _contractNameController.text = customer.contractName;
      _purchasePriceController.text = customer.purchasePrice > 0
          ? customer.purchasePrice.toString()
          : '';
      _installmentAmountController.text = customer.installmentAmount > 0
          ? customer.installmentAmount.toString()
          : '';
      _firstInstallmentDateController.text = customer.firstInstallmentDate;
      _descriptionController.text = customer.description;
      _advancePaymentController.text = customer.downPayment.toString();
      _totalCostController.text = customer.sellingPrice.toString();
      _debtAmountController.text = customer.debtAmount.toString();

      _installmentType = customer.installmentType;
    } else {
      _selectedGroupId = _otherGroupId;
      _selectedGroupName = _otherGroupName;

      _contractDateController.text = DateTime.now().toString().split(' ')[0];
    }

    _totalCostController.addListener(_calculateDebt);
    _advancePaymentController.addListener(_calculateDebt);
    _installmentAmountController.addListener(_calculateDebt);

    _calculateDebt();
  }

  CustomerModel _buildCustomerModel() {
    final sellingPrice = double.tryParse(_totalCostController.text) ?? 0;

    final purchasePrice = double.tryParse(_purchasePriceController.text) ?? 0;

    final downPayment = double.tryParse(_advancePaymentController.text) ?? 0;

    final debtAmount = double.tryParse(_debtAmountController.text) ?? 0;

    final installmentsCount = _calculateInstallmentsCount();

    final installmentAmount =
        double.tryParse(_installmentAmountController.text.trim()) ?? 0;

    return CustomerModel(
      id: widget.customer?.id ?? '',
      imageUrl: widget.customer?.imageUrl ?? '',
      paidValue: widget.customer?.paidValue ?? 0,
      isDownPaymentPaid: widget.customer?.isDownPaymentPaid ?? false,
      downPaymentPaidAtDate: widget.customer?.downPaymentPaidAtDate ?? '',
      downPaymentPaidAmount: widget.customer?.downPaymentPaidAmount ?? 0,
      schedule: widget.customer?.schedule ?? [],
      customerName: _nameController.text.trim(),
      customerPhone: _phoneNumber1Controller.text.trim(),
      phoneNumber1: _phoneNumber1Controller.text.trim(),
      phoneNumber2: _phoneNumber2Controller.text.trim(),
      address: _addressController.text.trim(),
      groupId: _selectedGroupId,
      groupName: _selectedGroupName,
      contractDate: _contractDateController.text,
      contractName: _contractNameController.text.trim(),
      purchasePrice: purchasePrice,
      sellingPrice: sellingPrice,
      downPayment: downPayment,
      debtAmount: debtAmount,
      installmentAmount: installmentAmount,
      installmentType: _installmentType,
      installmentsCount: installmentsCount,
      firstInstallmentDate: _firstInstallmentDateController.text,
      status: 'Up to Date',
      nextDueDate: _firstInstallmentDateController.text,
      description: _descriptionController.text.trim(),
    );
  }

  Future<void> _saveCustomer() async {
    final l10n = AppLocalizations.of(context)!;

    UiUtils.showLoading(context);

    await _addCustomerCubit.addCustomer(
      customer: _buildCustomerModel(),
      image: _selectedImage,
    );

    if (!mounted) return;

    UiUtils.hideLoading(context);

    final state = _addCustomerCubit.state;

    if (state is AddCustomerSuccess) {
      UiUtils.showToast(l10n.customerAddedSuccessfully);

      Navigator.of(context).pop(state.customer);
    } else if (state is AddCustomerFailure) {
      UiUtils.showError(context, state.message);
    }
  }

  int _calculateInstallmentsCount() {
    final sellingPrice = double.tryParse(_totalCostController.text.trim()) ?? 0;

    final downPayment =
        double.tryParse(_advancePaymentController.text.trim()) ?? 0;

    final installmentAmount =
        double.tryParse(_installmentAmountController.text.trim()) ?? 0;

    final debt = _addCustomerCubit.calculateDebt(sellingPrice, downPayment);

    return _addCustomerCubit.calculateInstallmentsCount(
      debt: debt,
      installmentAmount: installmentAmount,
    );
  }

  @override
  void dispose() {
    _totalCostController.removeListener(_calculateDebt);
    _advancePaymentController.removeListener(_calculateDebt);
    _installmentAmountController.removeListener(_calculateDebt);

    _nameController.dispose();
    _phoneNumber1Controller.dispose();
    _phoneNumber2Controller.dispose();
    _addressController.dispose();

    _contractDateController.dispose();
    _contractNameController.dispose();
    _purchasePriceController.dispose();
    _installmentAmountController.dispose();
    _firstInstallmentDateController.dispose();
    _descriptionController.dispose();
    _advancePaymentController.dispose();
    _totalCostController.dispose();
    _debtAmountController.dispose();

    _addCustomerCubit.close();

    super.dispose();
  }

  void _showConfirmDialog() {
    final l10n = AppLocalizations.of(context)!;

    final debt = double.tryParse(_debtAmountController.text.trim()) ?? 0;

    final installmentAmount =
        double.tryParse(_installmentAmountController.text.trim()) ?? 0;

    if (debt > 0 && installmentAmount <= 0) {
      UiUtils.showError(context, '${l10n.validInstallmentAmount} ');
      return;
    }

    if (debt > 0 && _firstInstallmentDateController.text.trim().isEmpty) {
      UiUtils.showError(context, l10n.selectFirstInstallmentDate);
      return;
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedGroupId.trim().isEmpty) {
      UiUtils.showError(context, l10n.selectGroup);
      return;
    }

    showDialog(
      context: context,
      builder: (context) => ConfirmContractDialog(
        groupName: _selectedGroupName,
        phone: [
          _phoneNumber1Controller.text.trim(),
          _phoneNumber2Controller.text.trim(),
        ].where((phone) => phone.isNotEmpty).join('\n'),
        address: _addressController.text.trim(),
        customerName: _nameController.text.trim(),
        contractDate: _contractDateController.text.trim(),
        contractName: _contractNameController.text.trim(),
        purchasePrice: _purchasePriceController.text.trim(),
        installmentAmount: _installmentAmountController.text.trim(),
        installmentType: _installmentType,
        installmentsCount: _calculateInstallmentsCount(),
        firstInstallmentDate: _firstInstallmentDateController.text.trim(),
        advancePayment: _advancePaymentController.text.trim(),
        totalCost: _totalCostController.text.trim(),
        debtAmount: _debtAmountController.text.trim(),
        description: _descriptionController.text.trim(),
        onConfirm: _saveCustomer,
      ),
    );
  }

  Future<void> _selectDate(TextEditingController controller) async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(1980),
      lastDate: DateTime(2100),
      builder: (pickerContext, child) {
        return Localizations.override(
          context: pickerContext,
          delegates: const [SaturdayMaterialLocalizationsDelegate()],
          child: Theme(data: Theme.of(context), child: child!),
        );
      },
    );

    if (pickedDate != null && mounted) {
      setState(() {
        controller.text = pickedDate.toString().split(' ')[0];
      });
    }
  }

  void _calculateDebt() {
    final sellingPrice = double.tryParse(_totalCostController.text) ?? 0;

    final downPayment = double.tryParse(_advancePaymentController.text) ?? 0;

    final debt = _addCustomerCubit.calculateDebt(sellingPrice, downPayment);

    final formattedDebt = debt.toStringAsFixed(2);

    if (_debtAmountController.text != formattedDebt) {
      _debtAmountController.text = formattedDebt;
    }

    if (mounted) {
      setState(() {});
    }
  }

  List<MapEntry<String, String>> _buildGroupsList(
    List<Map<String, dynamic>> records,
  ) {
    final groupsList = <MapEntry<String, String>>[
      const MapEntry(_otherGroupId, _otherGroupName),
    ];

    final usedIds = <String>{_otherGroupId};

    for (final record in records) {
      final id = record['id']?.toString().trim() ?? '';
      final name = record['groupTitle']?.toString().trim() ?? '';

      if (id.isEmpty || name.isEmpty || usedIds.contains(id)) {
        continue;
      }

      // Do not show the system Other group as a normal saved group.
      if (id == 'system_other_group') {
        continue;
      }

      usedIds.add(id);
      groupsList.add(MapEntry(id, name));
    }

    return groupsList;
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(
          widget.customer == null || widget.customer!.id.isEmpty
              ? appLocalizations.addNewCustomer
              : appLocalizations.editCustomer,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: REdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                StreamBuilder<List<Map<String, dynamic>>>(
                  stream: TaqseetFirestoreServices.localRecordsStream(
                    type: 'group',
                  ),
                  builder: (context, snapshot) {
                    final records = snapshot.data ?? <Map<String, dynamic>>[];

                    final groupsList = _buildGroupsList(records);

                    return PersonalInformationCard(
                      selectedGroupId: _selectedGroupId,
                      groupsList: groupsList,
                      selectedImage: _selectedImage,
                      existingImagePath: widget.customer?.imageUrl ?? '',
                      onGroupChanged: (value) {
                        final selectedGroup = groupsList.firstWhere(
                          (group) => group.key == (value ?? ''),
                          orElse: () =>
                              const MapEntry(_otherGroupId, _otherGroupName),
                        );

                        setState(() {
                          _selectedGroupId = selectedGroup.key;
                          _selectedGroupName = selectedGroup.value;
                        });
                      },
                      onImageChanged: (image) {
                        setState(() {
                          _selectedImage = image;
                        });
                      },
                      nameController: _nameController,
                      phoneNumber1Controller: _phoneNumber1Controller,
                      phoneNumber2Controller: _phoneNumber2Controller,
                      addressController: _addressController,
                    );
                  },
                ),
                SizedBox(height: 16.h),
                ContractInformationCard(
                  contractDateController: _contractDateController,
                  contractNameController: _contractNameController,
                  purchasePriceController: _purchasePriceController,
                  installmentAmountController: _installmentAmountController,
                  firstInstallmentDateController:
                      _firstInstallmentDateController,
                  descriptionController: _descriptionController,
                  advancePaymentController: _advancePaymentController,
                  totalCostController: _totalCostController,
                  debtAmountController: _debtAmountController,
                  installmentType: _installmentType,
                  installmentsCount: _calculateInstallmentsCount(),
                  onInstallmentTypeChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _installmentType = value;
                      });

                      _calculateDebt();
                    }
                  },
                  onSelectContractDate: () =>
                      _selectDate(_contractDateController),
                  onSelectFirstInstallmentDate: () =>
                      _selectDate(_firstInstallmentDateController),
                ),
                SizedBox(height: 24.h),
                ElevatedButton(
                  onPressed: _showConfirmDialog,
                  child: Text(appLocalizations.save),
                ),
                SizedBox(height: 16.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
