/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   main.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:13:51 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	main(int argc, char **argv)
{
	t_params	params;
	t_sim		sim;

	if (!parse_args(argc, argv, &params))
		return (1);
	if (params.nb_compiles_required == 0)
	{
		printf("Nothing to compile\n");
		return (0);
	}
	if (!sim_init(&sim, &params))
		return (1);
	if (!start_simulation(&sim))
	{
		sim_destroy(&sim);
		return (1);
	}
	join_simulation(&sim);
	sim_destroy(&sim);
	return (0);
}
