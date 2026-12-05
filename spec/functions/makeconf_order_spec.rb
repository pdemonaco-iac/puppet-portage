# frozen_string_literal: true

require 'spec_helper'

describe 'portage::makeconf_order' do
  it { is_expected.to run.with_params({}).and_return([]) }
  it { is_expected.to run.with_params({ 'B' => 1, 'A' => true }).and_return(%w[B A]) }

  it 'emits referenced variables first' do
    is_expected.to run.with_params(
      'FCFLAGS' => ['$CXXFLAGS'], 'CXXFLAGS' => ['${COMMON_FLAGS}'], 'CFLAGS' => ['${COMMON_FLAGS}'], 'COMMON_FLAGS' => ['-O2'],
    ).and_return(%w[COMMON_FLAGS CXXFLAGS FCFLAGS CFLAGS])
  end

  it 'ignores self-references and unmanaged variables' do
    is_expected.to run.with_params('MAKEOPTS' => ['${MAKEOPTS}', '$NPROC'], 'A' => 'x').and_return(%w[MAKEOPTS A])
  end

  it 'falls back to declaration order on cycles' do
    is_expected.to run.with_params('B' => '$A', 'A' => '${B}', 'C' => 'x').and_return(%w[C B A])
  end
end
