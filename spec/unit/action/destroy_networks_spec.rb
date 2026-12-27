# frozen_string_literal: true

require_relative '../../spec_helper'

require 'vagrant-libvirt/errors'
require 'vagrant-libvirt/util/error_codes'
require 'vagrant-libvirt/action/destroy_networks'

describe VagrantPlugins::ProviderLibvirt::Action::DestroyNetworks do
  subject { described_class.new(app, env) }

  include_context 'unit'
  include_context 'libvirt'

  let(:libvirt_client) { double('libvirt_client') }
  let(:network) { double('network', name: 'vagrant-libvirt', active?: true) }
  let(:port) { double('port') }
  let(:uuid) { '7a1a4a3c-33f8-4b4b-9f5e-3f1a8e0e7f10' }
  let(:created_networks) { machine.data_dir + 'created_networks' }

  before do
    allow(logger).to receive(:info)
    allow(libvirt_client).to receive(:lookup_network_by_uuid)
      .with("#{uuid}\n").and_return(network)
    allow(machine).to receive(:id=)
  end

  describe '#call' do
    context 'when the machine created no networks' do
      it 'should not look for any' do
        expect(libvirt_client).to_not receive(:lookup_network_by_uuid)
        expect(machine).to receive(:id=).with(nil)

        subject.call(env)
      end
    end

    context 'when the machine created a network' do
      before { created_networks.write("#{uuid}\n") }

      it 'should remove the network if it has no ports' do
        allow(network).to receive(:list_all_ports).and_return([])
        expect(network).to receive(:destroy).ordered
        expect(network).to receive(:undefine).ordered
        expect(machine).to receive(:id=).with(nil)

        subject.call(env)

        expect(created_networks).to_not exist
      end

      it 'should keep the network if it still has ports' do
        # no connections attribute, as after a live update of the network
        allow(network).to receive(:xml_desc).and_return('<network/>')
        allow(network).to receive(:list_all_ports).and_return([port])
        expect(network).to_not receive(:destroy)
        expect(network).to_not receive(:undefine)
        expect(machine).to receive(:id=).with(nil)

        subject.call(env)

        expect(created_networks.read).to eq("#{uuid}\n")
      end

      it 'should only undefine an inactive network' do
        allow(network).to receive(:active?).and_return(false)
        # libvirt raises an error when listing the ports of an inactive network
        expect(network).to_not receive(:list_all_ports)
        expect(network).to_not receive(:destroy)
        expect(network).to receive(:undefine)

        subject.call(env)
      end

      it 'should carry on if the network is already gone' do
        error = ::Libvirt::RetrieveError.new('network not found')
        allow(error).to receive(:libvirt_code)
          .and_return(VagrantPlugins::ProviderLibvirt::Util::ErrorCodes::VIR_ERR_NO_NETWORK)
        allow(libvirt_client).to receive(:lookup_network_by_uuid).and_raise(error)
        expect(machine).to receive(:id=).with(nil)

        subject.call(env)

        expect(created_networks).to_not exist
      end
    end
  end
end
