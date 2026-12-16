/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   coder_init.c                                       :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:10:36 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

void	destroy_coders(t_coder *coders, int n)
{
	int	i;

	i = 0;
	while (i < n)
	{
		pthread_mutex_destroy(&coders[i].mutex);
		i++;
	}
	free(coders);
}

static void	set_dongles(t_sim *sim, t_coder *c, int i)
{
	int	left;
	int	right;

	left = i;
	right = (i + 1) % sim->params.nb_coders;
	if (left < right)
	{
		c->first = &sim->dongles[left];
		c->second = &sim->dongles[right];
	}
	else
	{
		c->first = &sim->dongles[right];
		c->second = &sim->dongles[left];
	}
}

static int	init_one(t_sim *sim, t_coder *c, int i)
{
	c->id = i + 1;
	c->sim = sim;
	c->nb_compiles = 0;
	c->last_compile_start = 0;
	c->blocked_on = NULL;
	set_dongles(sim, c, i);
	return (pthread_mutex_init(&c->mutex, NULL) == 0);
}

int	init_coders(t_sim *sim)
{
	int	i;

	sim->coders = malloc(sizeof(t_coder) * sim->params.nb_coders);
	if (!sim->coders)
		return (0);
	i = 0;
	while (i < sim->params.nb_coders)
	{
		if (!init_one(sim, &sim->coders[i], i))
		{
			destroy_coders(sim->coders, i);
			sim->coders = NULL;
			return (0);
		}
		i++;
	}
	return (1);
}
