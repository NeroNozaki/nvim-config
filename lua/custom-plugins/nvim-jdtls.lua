vim.pack.add { gh "mfussenegger/nvim-jdtls" }

local function project_source_paths(root)
	if not root then
		return nil
	end

	for _, marker in ipairs {
		'pom.xml',
		'build.gradle',
		'build.gradle.kts',
		'settings.gradle',
		'settings.gradle.kts',
		'.project',
		'.classpath',
	} do
		if vim.fn.filereadable(root .. '/' .. marker) == 1 then
			return nil
		end
	end

	if vim.fn.isdirectory(root .. '/src/main/java') == 1 then
		return { 'src/main/java' }
	end

	if vim.fn.isdirectory(root .. '/src') == 1 then
		return { 'src' }
	end
end

vim.api.nvim_create_autocmd('FileType', {
	pattern = 'java',
	callback = function()
		-- ~/.config/nvim/ftplugin/java.lua

		local jdtls = require 'jdtls'
		local jdtls_install = vim.fn.expand '~/.emacs.d/share/eclipse.jdt.ls'

		local root_dir = require('jdtls.setup').find_root {
			'.git', '.project', '.classpath', 'mvnw', 'gradlew',
			'pom.xml', 'build.gradle', 'build.gradle.kts',
			'settings.gradle', 'settings.gradle.kts',
		}

		-- Platform-specific shared (read-only) configuration folder
		local config_dir = (vim.fn.has 'mac' == 1 and 'config_mac')
		or (vim.fn.has 'unix' == 1 and 'config_linux')
		or 'config_win'
		local shared_config = jdtls_install .. '/' .. config_dir

		-- One workspace directory per project (required by jdtls).
		-- Key it off the project root, not the current directory, so opening the
		-- same project from different subdirectories reuses one workspace.
		local project_name = vim.fn.fnamemodify(root_dir or vim.fn.getcwd(), ':t')
		local workspace_dir = vim.fn.stdpath 'cache' .. '/jdtls-workspace/' .. project_name

		-- Keep jdtls' writable configuration area separate from the shared
		-- (read-only) one. Pointing -configuration directly at the shared config
		-- corrupts the Eclipse preferences service and breaks diagnostics with
		-- "NullPointerException ... service is null".
		local local_config = vim.fn.stdpath 'cache' .. '/jdtls-config/' .. project_name

		local launcher_jar = vim.fn.glob(jdtls_install .. '/plugins/org.eclipse.equinox.launcher_*.jar', false, true)[1]
		if not launcher_jar then
			vim.notify('jdtls not found at ' .. jdtls_install, vim.log.levels.ERROR)
			return
		end

		-- Register the installed JDK as the default runtime so unmanaged projects
		-- (no pom/gradle) get the correct compiler compliance. Without this,
		-- jdtls falls back to an old default and reports newer features (e.g.
		-- text blocks, records) as errors even though the code compiles fine.
		local jdk_home = vim.fn.fnamemodify(vim.fn.resolve(vim.fn.exepath 'javac'), ':h:h')
		local jdk_major = '21'
		local release_file = jdk_home .. '/release'
		if vim.fn.filereadable(release_file) == 1 then
			local release = table.concat(vim.fn.readfile(release_file), '\n')
			jdk_major = release:match 'JAVA_VERSION="(%d+)' or jdk_major
		end

		local settings = {
			java = {
				configuration = {
					runtimes = {
						{ name = 'JavaSE-' .. jdk_major, path = jdk_home, default = true },
					},
				},
			},
		}

		local source_paths = project_source_paths(root_dir)
		if source_paths then
			settings.java.project = {
				sourcePaths = source_paths,
			}
		end

		local config = {
			cmd = {
			  'java',
			  '-Declipse.application=org.eclipse.jdt.ls.core.id1',
			  '-Dosgi.bundles.defaultStartLevel=4',
			  '-Declipse.product=org.eclipse.jdt.ls.core.product',
			  '-Dosgi.checkConfiguration=true',
			  '-Dosgi.sharedConfiguration.area=' .. shared_config,
			  '-Dosgi.sharedConfiguration.area.readOnly=true',
			  '-Dosgi.configuration.cascaded=true',
			  '-Xms1G',
			  '-Xmx1g',
			  '--add-modules=ALL-SYSTEM',
			  '--add-opens', 'java.base/java.util=ALL-UNNAMED',
			  '--add-opens', 'java.base/java.lang=ALL-UNNAMED',
			  '-jar', launcher_jar,
			  '-configuration', local_config,
			  '-data', workspace_dir,
			},

			root_dir = root_dir,
			settings = settings,
			init_options = source_paths and { settings = settings } or nil,
		}

		jdtls.start_or_attach(config)
	end,
})

vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)

        if client and client.name == "jdtls" then
            vim.lsp.semantic_tokens.enable(false, {
                bufnr = args.buf,
                client_id = client.id,
            })
        end
    end,
})
