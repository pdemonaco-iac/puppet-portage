# frozen_string_literal: true

require 'spec_helper'

describe 'portage::makeconf_order' do
  it { is_expected.to run.with_params({}).and_return([]) }
  it { is_expected.to run.with_params({ 'B' => 1, 'A' => true }).and_return(%w[A B]) }

  it 'emits referenced variables first' do
    is_expected.to run.with_params(
      'COMMON_FLAGS' => ['-O2'], 'CFLAGS' => ['${COMMON_FLAGS}'], 'CXXFLAGS' => ['${COMMON_FLAGS}'], 'FCFLAGS' => ['$CXXFLAGS'],
    ).and_return(%w[COMMON_FLAGS CFLAGS CXXFLAGS FCFLAGS])
  end

  it 'ignores self-references and unmanaged variables' do
    is_expected.to run.with_params('MAKEOPTS' => ['${MAKEOPTS}', '$NPROC'], 'A' => 'x').and_return(%w[A MAKEOPTS])
  end

  it 'falls back to alphabetical order on cycles' do
    is_expected.to run.with_params('B' => '$A', 'A' => '${B}', 'C' => 'x').and_return(%w[C A B])
  end
end
